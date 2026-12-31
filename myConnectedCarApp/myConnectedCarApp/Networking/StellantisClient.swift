import Foundation

/// Client REST de l'API Stellantis Connected Car v4 (lecture seule).
/// Gère l'en-tête `Bearer` + `x-introspect-realm` et le rafraîchissement sur 401.
@MainActor
final class StellantisClient: APIClient {
    static let shared = StellantisClient()
    private let session = URLSession.shared

    // MARK: - API

    func vehicles() async throws -> [Vehicle] {
        let url = connectedCarURL("/user/vehicles")
        let list: VehicleList = try await get(url)
        return list.embedded.vehicles
    }

    func status(vehicleID: String) async throws -> VehicleStatus {
        let url = connectedCarURL("/user/vehicles/\(vehicleID)/status")
        return try await get(url)
    }

    func maintenance(vehicleID: String) async throws -> VehicleMaintenance {
        let url = connectedCarURL("/user/vehicles/\(vehicleID)/maintenance")
        return try await get(url)
    }

    func trips(vehicleID: String, since: String?) async throws -> [Trip] {
        var extra = [URLQueryItem(name: "distance", value: "0.1-")]
        if let since, !since.isEmpty {
            extra.append(URLQueryItem(name: "timestamps", value: since + "/"))
        }
        var all: [Trip] = []
        var pageToken: String?
        var pages = 0
        while pages < 30 {
            var pageExtra = extra
            if let pageToken {
                pageExtra.append(URLQueryItem(name: "pageToken", value: pageToken))
            }
            let url = connectedCarURL("/user/vehicles/\(vehicleID)/trips", extra: pageExtra)
            let page: Trips
            do {
                page = try await get(url)
            } catch APIError.http(404, _) {
                break // Aucun trajet sur la période.
            }
            all.append(contentsOf: page.embedded.trips)
            // On reconstruit l'URL de la page suivante avec notre client_id,
            // plutôt que de suivre le lien brut (qui peut être incomplet).
            guard let nextHref = page.links?.next?.href,
                  let token = Self.pageToken(from: nextHref), token != pageToken else { break }
            pageToken = token
            pages += 1
        }
        return all
    }

    private static func pageToken(from href: String) -> String? {
        URLComponents(string: href)?.queryItems?.first(where: { $0.name == "pageToken" })?.value
    }

    func alerts(vehicleID: String) async throws -> [VehicleAlert] {
        let url = connectedCarURL("/user/vehicles/\(vehicleID)/alerts")
        do {
            let alerts: Alerts = try await get(url)
            return alerts.embedded.alerts
        } catch {
            return try Self.emptyIfNotFound { throw error }
        }
    }

    /// L'API répond 404 (« No alert was found ») quand la liste est vide : ce n'est pas une erreur.
    static func emptyIfNotFound<T>(_ body: () throws -> [T]) throws -> [T] {
        do {
            return try body()
        } catch APIError.http(404, _) {
            return []
        }
    }

    /// `customer_id` (utilisé par les commandes MQTT), via l'endpoint car-associations.
    func customerID() async throws -> String {
        var components = URLComponents(url: AppConfig.apiBaseURL, resolvingAgainstBaseURL: false)!
        components.path = "/applications/cvs/v4/mauv/car-associations"
        components.queryItems = [
            URLQueryItem(name: "client_id", value: AppConfig.clientID),
            URLQueryItem(name: "locale", value: AppConfig.brand.locale)
        ]
        guard let url = components.url else { throw APIError.invalidResponse }

        struct Association: Decodable { let customer: String? }
        let list: [Association] = try await perform(
            url,
            method: "GET",
            additionalHeaders: ["x-transaction-id": "1234"]
        )
        guard let customer = list.first?.customer, !customer.isEmpty else {
            throw APIError.message(String(localized: "Identifiant client introuvable."))
        }
        return customer
    }

    /// Demande l'envoi d'un code SMS pour l'activation OTP InWebo.
    func requestSMSCode() async throws {
        var components = URLComponents(url: AppConfig.apiBaseURL, resolvingAgainstBaseURL: false)!
        components.path = "/applications/cvs/v4/mobile/smsCode"
        components.queryItems = [URLQueryItem(name: "client_id", value: AppConfig.clientID)]
        guard let url = components.url else { throw APIError.invalidResponse }
        try await performWithoutContent(url, method: "POST")
    }

    // MARK: - Interne

    private func connectedCarURL(_ path: String, extra: [URLQueryItem] = []) -> URL {
        var components = URLComponents(url: AppConfig.connectedCarBaseURL, resolvingAgainstBaseURL: false)!
        components.path += path
        components.queryItems = [
            URLQueryItem(name: "client_id", value: AppConfig.clientID),
            URLQueryItem(name: "locale", value: AppConfig.brand.locale)
        ] + extra
        return components.url!
    }

    private func get<T: Decodable>(_ url: URL) async throws -> T {
        try await perform(url, method: "GET")
    }

    private func performWithoutContent(_ url: URL, method: String) async throws {
        let _: EmptyDecodable = try await perform(url, method: method)
    }

    private func perform<T: Decodable>(
        _ url: URL,
        method: String,
        additionalHeaders: [String: String]
    ) async throws -> T {
        try await perform(url, method: method, additionalHeaders: additionalHeaders, retried: false)
    }

    private struct EmptyDecodable: Decodable {
        init(from decoder: Decoder) throws {}
    }

    private func perform<T: Decodable>(
        _ url: URL,
        method: String,
        additionalHeaders: [String: String] = [:],
        retried: Bool = false
    ) async throws -> T {
        var request = URLRequest(url: url)
        request.httpMethod = method
        request.timeoutInterval = AppConfig.requestTimeout
        let usedToken = StellantisAuth.shared.tokens?.accessToken
        if let token = usedToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.setValue(AppConfig.brand.realm, forHTTPHeaderField: "x-introspect-realm")
        request.setValue("application/hal+json", forHTTPHeaderField: "Accept")
        for (name, value) in additionalHeaders {
            request.setValue(value, forHTTPHeaderField: name)
        }

        let endpoint = NetworkDebugLog.endpoint(url)
        NetworkDebugLog.shared.record("\(method) \(endpoint)")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch {
            NetworkDebugLog.shared.record("\(method) \(endpoint) → \(error.localizedDescription)")
            throw error
        }
        guard let http = response as? HTTPURLResponse else {
            NetworkDebugLog.shared.record("\(method) \(endpoint) → invalid response")
            throw APIError.invalidResponse
        }
        NetworkDebugLog.shared.record("\(method) \(endpoint) → HTTP \(http.statusCode)")
        if http.statusCode == 401, !retried {
            // Une requête parallèle a pu déjà renouveler le jeton (limite : 6 renouvellements / 30 min).
            if StellantisAuth.shared.tokens?.accessToken == usedToken {
                NetworkDebugLog.shared.record("\(method) \(endpoint) → refreshing token")
                try await StellantisAuth.shared.refresh()
            }
            return try await perform(
                url,
                method: method,
                additionalHeaders: additionalHeaders,
                retried: true
            )
        }
        guard (200..<300).contains(http.statusCode) else {
            let summary = NetworkDebugLog.bodySummary(data)
            NetworkDebugLog.shared.record("\(method) \(endpoint) ERROR body: \(summary)")
            throw APIError.http(http.statusCode, summary)
        }
        do {
            if data.isEmpty, T.self == EmptyDecodable.self {
                return try JSONDecoder().decode(T.self, from: Data("{}".utf8))
            }
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            NetworkDebugLog.shared.record("\(method) \(endpoint) DECODING ERROR: \(error.localizedDescription)")
            throw APIError.decoding(error)
        }
    }
}
