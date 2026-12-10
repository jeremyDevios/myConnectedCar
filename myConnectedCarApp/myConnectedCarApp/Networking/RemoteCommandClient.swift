import Foundation
import Network

/// Commandes à distance (clim / préconditionnement, charge…).
///
/// Flux sécurisé :
/// 1. OTP InWebo (2FA) → code à usage unique ;
/// 2. `POST /connectedcar/v4/virtualkey/remoteaccess/token` (grant_type=password,
///    password=OTP, via le Bearer OAuth + `x-introspect-realm`) → token « remote access » ;
/// 3. Publication MQTT chiffrée (TLS) sur `mwa.mpsa.com:8885`.
@MainActor
final class RemoteCommandClient {
    static let shared = RemoteCommandClient()

    private init() {}

    /// Récupère le token « remote access » à partir d'un code OTP InWebo.
    func remoteAccessToken(otpCode: String) async throws -> String {
        let urlString = AppConfig.apiBaseURL.absoluteString
            + "/connectedcar/v4/virtualkey/remoteaccess/token?client_id="
            + AppConfig.clientID
        var request = URLRequest(url: URL(string: urlString)!)
        request.httpMethod = "POST"
        if let token = StellantisAuth.shared.tokens?.accessToken {
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        }
        request.setValue(AppConfig.brand.realm, forHTTPHeaderField: "x-introspect-realm")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(["grant_type": "password", "password": otpCode])

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw APIError.http((response as? HTTPURLResponse)?.statusCode ?? -1,
                                String(data: data, encoding: .utf8) ?? "")
        }
        struct TokenResponse: Decodable { let accessToken: String }
        return try JSONDecoder().decode(TokenResponse.self, from: data).accessToken
    }

    /// Déclenche / arrête le préconditionnement (clim à distance).
    func precondition(vin: String, customerID: String, remoteToken: String, activate: Bool) async throws {
        let topic = "psa/RemoteServices/from/cid/\(customerID)/ThermalPrecond"
        let payload: [String: Any] = [
            "access_token": remoteToken,
            "customer_id": customerID,
            "correlation_id": UUID().uuidString.replacingOccurrences(of: "-", with: ""),
            "req_date": ISO8601DateFormatter().string(from: Date()),
            "vin": vin,
            "req_parameters": [
                "asap": activate ? "activate" : "deactivate",
                "programs": Self.defaultPreconditioningPrograms
            ]
        ]
        let jsonData = try JSONSerialization.data(withJSONObject: payload)
        let json = String(data: jsonData, encoding: .utf8) ?? ""
        try await MQTTClient.publish(host: "mwa.mpsa.com", port: 8885,
                                     username: "IMA_OAUTH_ACCESS_TOKEN", password: remoteToken,
                                     topic: topic, payload: json)
    }

    /// Programmes de préconditionnement par défaut (valeurs « inactif » de l'app officielle).
    static let defaultPreconditioningPrograms: [String: [String: Any]] = [
        "program1": ["day": [0, 0, 0, 0, 0, 0, 0], "hour": 34, "minute": 7, "on": 0],
        "program2": ["day": [0, 0, 0, 0, 0, 0, 0], "hour": 34, "minute": 7, "on": 0],
        "program3": ["day": [0, 0, 0, 0, 0, 0, 0], "hour": 34, "minute": 7, "on": 0],
        "program4": ["day": [0, 0, 0, 0, 0, 0, 0], "hour": 34, "minute": 7, "on": 0]
    ]
}

/// Client MQTT 3.1.1 minimal (TLS) : CONNECT + PUBLISH d'une commande.
nonisolated enum MQTTClient {
    static func publish(host: String, port: UInt16, username: String, password: String,
                        topic: String, payload: String) async throws {
        let parameters = NWParameters(tls: NWProtocolTLS.Options())
        let connection = NWConnection(host: NWEndpoint.Host(host),
                                      port: NWEndpoint.Port(rawValue: port)!,
                                      using: parameters)

        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    let connect = connectPacket(clientID: "myCar-\(UUID().uuidString.prefix(8))",
                                                username: username, password: password)
                    connection.send(content: connect, completion: .contentProcessed { _ in
                        // On envoie PUBLISH juste après CONNECT (QoS 0, fire-and-forget).
                        connection.send(content: publishPacket(topic: topic, payload: payload),
                                        completion: .contentProcessed { _ in
                            connection.cancel()
                            continuation.resume()
                        })
                    })
                case .failed(let error):
                    connection.cancel()
                    continuation.resume(throwing: error)
                case .cancelled:
                    break
                default:
                    break
                }
            }
            connection.start(queue: .global())
        }
    }

    // MARK: - Encodage MQTT 3.1.1

    private static func connectPacket(clientID: String, username: String, password: String) -> Data {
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

    private static func publishPacket(topic: String, payload: String) -> Data {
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
