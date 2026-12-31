import Foundation
import Network

/// Commandes à distance (clim / préconditionnement, charge…).
///
/// Flux sécurisé :
/// 1. OTP InWebo (2FA) → code à usage unique ;
/// 2. `POST /connectedcar/v4/virtualkey/remoteaccess/token` (grant_type=password,
///    password=OTP, via le Bearer OAuth + `x-introspect-realm`) → token « remote access »,
///    ensuite conservé et renouvelé par `RemoteTokenManager` ;
/// 3. Publication MQTT chiffrée (TLS) sur `mwa.mpsa.com:8885`.
@MainActor
final class RemoteCommandClient {
    static let shared = RemoteCommandClient()

    private init() {}

    /// Appel brut au point d'entrée des jetons « remote access ».
    func requestToken(_ body: [String: String]) async throws -> Data {
        try await requestToken(body, retried: false)
    }

    private func requestToken(_ body: [String: String], retried: Bool) async throws -> Data {
        var components = URLComponents(url: AppConfig.connectedCarBaseURL, resolvingAgainstBaseURL: false)
        components?.path += "/virtualkey/remoteaccess/token"
        components?.queryItems = [URLQueryItem(name: "client_id", value: AppConfig.clientID)]
        guard let url = components?.url else { throw APIError.invalidResponse }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        if let token = StellantisAuth.shared.tokens?.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.setValue(AppConfig.brand.realm, forHTTPHeaderField: "x-introspect-realm")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("application/hal+json", forHTTPHeaderField: "Accept")
        request.httpBody = try JSONEncoder().encode(body)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw APIError.invalidResponse }
        NetworkDebugLog.shared.record("REMOTE TOKEN (\(body["grant_type"] ?? "?")) → HTTP \(http.statusCode)")
        if http.statusCode == 401, !retried {
            try await StellantisAuth.shared.refresh() // Jeton OAuth2 expiré.
            return try await requestToken(body, retried: true)
        }
        guard (200..<300).contains(http.statusCode) else {
            let summary = NetworkDebugLog.bodySummary(data)
            NetworkDebugLog.shared.record("REMOTE TOKEN ERROR body: \(summary)")
            throw APIError.http(http.statusCode, summary)
        }
        return data
    }

    /// Déclenche / arrête le préconditionnement (clim à distance).
    func precondition(vin: String, customerID: String, activate: Bool,
                      programs: [String: ThermalProgram]) async throws {
        let topic = "psa/RemoteServices/from/cid/\(customerID)/ThermalPrecond"
        func send() async throws {
            let token = try await RemoteTokenManager.shared.accessToken()
            let payload = Self.preconditioningPayload(vin: vin, customerID: customerID, remoteToken: token,
                                                      activate: activate, programs: programs)
            let json = String(decoding: try JSONSerialization.data(withJSONObject: payload), as: UTF8.self)
            try await MQTTClient.publish(host: "mwa.mpsa.com", port: 8885,
                                         username: "IMA_OAUTH_ACCESS_TOKEN", password: token,
                                         topic: topic, payload: json)
        }
        do {
            try await send()
        } catch MQTTError.refused(let code) where code == 4 || code == 5 {
            // Jeton refusé avant son échéance : on le renouvelle une fois.
            RemoteTokenManager.shared.invalidateAccessToken()
            try await send()
        }
    }

    static func preconditioningPayload(vin: String, customerID: String, remoteToken: String,
                                       activate: Bool, programs: [String: ThermalProgram],
                                       date: Date = Date(), uuid: UUID = UUID()) -> [String: Any] {
        let stamp = DateFormatter()
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.timeZone = TimeZone(identifier: "UTC")
        stamp.dateFormat = "yyyyMMddHHmmssSSS"
        let identifier = uuid.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        return [
            "access_token": remoteToken,
            "customer_id": customerID,
            "correlation_id": identifier + stamp.string(from: date),
            "req_date": ISO8601DateFormatter().string(from: date),
            "vin": vin,
            "req_parameters": [
                "asap": activate ? "activate" : "deactivate",
                "programs": programs.mapValues(\.payload)
            ] as [String: Any]
        ]
    }
}

nonisolated enum MQTTError: LocalizedError {
    case timeout
    case refused(UInt8)
    case invalidResponse

    var errorDescription: String? {
        switch self {
        case .timeout: return String(localized: "Le véhicule n'est pas joignable pour le moment.")
        case .refused(let code): return String(localized: "Commande refusée par le serveur (\(Int(code))).")
        case .invalidResponse: return String(localized: "Réponse inattendue du serveur.")
        }
    }
}

/// Client MQTT 3.1.1 minimal (TLS) : CONNECT → CONNACK → PUBLISH (QoS 0) → DISCONNECT.
/// QoS 0 : la réussite signifie « commande transmise au serveur », pas « exécutée par le véhicule ».
nonisolated enum MQTTClient {
    static func publish(host: String, port: UInt16, username: String, password: String,
                        topic: String, payload: String, timeout: Double = 15) async throws {
        guard let endpointPort = NWEndpoint.Port(rawValue: port) else { throw MQTTError.invalidResponse }
        let connection = NWConnection(host: NWEndpoint.Host(host), port: endpointPort,
                                      using: NWParameters(tls: NWProtocolTLS.Options()))
        // File série : tous les rappels s'y exécutent, `isFinished` n'a donc pas d'accès concurrent.
        let queue = DispatchQueue(label: "app.vizualy.myConnectedCarApp.mqtt")

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            nonisolated(unsafe) var isFinished = false
            // Une continuation ne doit être reprise qu'une fois, quel que soit l'ordre des rappels.
            let finish: @Sendable (Result<Void, Error>) -> Void = { result in
                guard !isFinished else { return }
                isFinished = true
                connection.stateUpdateHandler = nil
                connection.cancel()
                continuation.resume(with: result)
            }

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    let connect = connectPacket(clientID: "myCar-\(UUID().uuidString.prefix(8))",
                                                username: username, password: password)
                    connection.send(content: connect, completion: .contentProcessed { error in
                        if let error { finish(.failure(error)) }
                    })
                    // CONNACK : 0x20 0x02 <session> <code retour, 0 = accepté>.
                    connection.receive(minimumIncompleteLength: 4, maximumLength: 4) { data, _, _, error in
                        if let error { return finish(.failure(error)) }
                        guard let data, data.count == 4, data[data.startIndex] == 0x20 else {
                            return finish(.failure(MQTTError.invalidResponse))
                        }
                        let code = data[data.startIndex + 3]
                        guard code == 0 else { return finish(.failure(MQTTError.refused(code))) }
                        let message = publishPacket(topic: topic, payload: payload) + Data([0xE0, 0x00])
                        connection.send(content: message, completion: .contentProcessed { error in
                            finish(error.map { .failure($0) } ?? .success(()))
                        })
                    }
                case .failed(let error):
                    finish(.failure(error))
                default:
                    break
                }
            }
            connection.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) { finish(.failure(MQTTError.timeout)) }
        }
    }

    // MARK: - Encodage MQTT 3.1.1

    static func connectPacket(clientID: String, username: String, password: String) -> Data {
        var payload = Data()
        payload += encodeString(clientID)
        payload += encodeString(username)
        payload += encodeString(password)

        var variableHeader = Data([0x00, 0x04]) + Data("MQTT".utf8) // protocol name
        variableHeader.append(0x04)                                  // level
        variableHeader.append(0xC2)                                  // clean session + user + pass
        variableHeader += Data([0x00, 0x78])                         // keepalive 120 s

        return packet(type: 0x10, flags: 0x00, body: variableHeader + payload)
    }

    static func publishPacket(topic: String, payload: String) -> Data {
        let body = encodeString(topic) + Data(payload.utf8)
        return packet(type: 0x30, flags: 0x00, body: body)
    }

    private static func packet(type: UInt8, flags: UInt8, body: Data) -> Data {
        var data = Data([type | flags])
        data += encodeRemainingLength(body.count)
        data += body
        return data
    }

    private static func encodeString(_ s: String) -> Data {
        let bytes = Data(s.utf8)
        return withUnsafeBytes(of: UInt16(bytes.count).bigEndian) { Data($0) } + bytes
    }

    private static func encodeRemainingLength(_ length: Int) -> Data {
        var value = length
        var out = Data()
        repeat {
            var byte = UInt8(value % 128)
            value /= 128
            if value > 0 { byte |= 0x80 }
            out.append(byte)
        } while value > 0
        return out
    }
}
