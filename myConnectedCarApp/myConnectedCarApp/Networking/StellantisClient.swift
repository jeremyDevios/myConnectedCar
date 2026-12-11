import Foundation

/// Client REST de l'API Stellantis Connected Car v4 (lecture seule).
/// Gère l'en-tête `Bearer` + `x-introspect-realm` et le rafraîchissement sur 401.
@MainActor
final class StellantisClient {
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

    func trips(vehicleID: String, since: String? = nil) async throws -> [Trip] {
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
            let page: Trips = try await get(url)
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

    /// Trajets récents (par défaut les 90 derniers jours).
    func recentTrips(vehicleID: String, days: Double = 90) async throws -> [Trip] {
        let since = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-days * 24 * 3600))
        return try await trips(vehicleID: vehicleID, since: since)
    }

    func lastTrip(vehicleID: String) async throws -> Trip? {
        let recent = try await recentTrips(vehicleID: vehicleID)
        return recent.sorted { ($0.startedDate ?? .distantPast) > ($1.startedDate ?? .distantPast) }.first
    }

    func alerts(vehicleID: String) async throws -> [VehicleAlert] {
        let url = connectedCarURL("/user/vehicles/\(vehicleID)/alerts")
        let alerts: Alerts = try await get(url)
        return alerts.embedded.alerts
    }

    /// `customer_id` (utilisé par les commandes MQTT), via l'endpoint car-associations.
    func customerID() async throws -> String {
        let urlString = AppConfig.apiBaseURL.absoluteString
            + "/applications/cvs/v4/mauv/car-associations?client_id=\(AppConfig.clientID)&locale=\(AppConfig.brand.locale)"
        var request = URLRequest(url: URL(string: urlString)!)
        if let token = StellantisAuth.shared.tokens?.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.setValue(AppConfig.brand.realm, forHTTPHeaderField: "x-introspect-realm")
        request.setValue("application/hal+json", forHTTPHeaderField: "Accept")
        request.setValue("1234", forHTTPHeaderField: "x-transaction-id")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw APIError.http((response as? HTTPURLResponse)?.statusCode ?? -1, String(data: data, encoding: .utf8) ?? "")
        }
        struct Association: Decodable { let customer: String? }
        let list = (try? JSONDecoder().decode([Association].self, from: data)) ?? []
        guard let customer = list.first?.customer, !customer.isEmpty else {
            throw APIError.http(-1, "customer_id introuvable")
        }
        return customer
    }

    /// Demande l'envoi d'un code SMS pour l'activation OTP InWebo.
    func requestSMSCode() async throws {
        let urlString = AppConfig.apiBaseURL.absoluteString
            + "/applications/cvs/v4/mobile/smsCode?client_id=\(AppConfig.clientID)"
        var request = URLRequest(url: URL(string: urlString)!)
        request.httpMethod = "POST"
        if let token = StellantisAuth.shared.tokens?.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.setValue(AppConfig.brand.realm, forHTTPHeaderField: "x-introspect-realm")
        request.setValue("application/hal+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw APIError.http((response as? HTTPURLResponse)?.statusCode ?? -1, String(data: data, encoding: .utf8) ?? "")
        }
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

    private func perform<T: Decodable>(_ url: URL, method: String, retried: Bool = false) async throws -> T {
        var request = URLRequest(url: url)
        request.httpMethod = method
        if let token = StellantisAuth.shared.tokens?.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.setValue(AppConfig.brand.realm, forHTTPHeaderField: "x-introspect-realm")
        request.setValue("application/hal+json", forHTTPHeaderField: "Accept")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }
        if http.statusCode == 401, !retried {
            try await StellantisAuth.shared.refresh()
            return try await perform(url, method: method, retried: true)
        }
        guard (200..<300).contains(http.statusCode) else {
            throw APIError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.decoding(error)
        }
    }
}
