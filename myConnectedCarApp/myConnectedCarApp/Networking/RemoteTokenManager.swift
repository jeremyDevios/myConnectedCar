import Foundation

/// Jetons « remote access » utilisés par les commandes à distance (distincts d'OAuth2).
struct RemoteTokens: Codable, Equatable {
    var accessToken: String
    var refreshToken: String?
    var obtainedAt: Date
}

/// Conserve et renouvelle le jeton « remote access ». Un code OTP n'est généré que si
/// aucun renouvellement n'est possible : Citroën en limite le nombre à environ 6 par jour.
@MainActor
final class RemoteTokenManager {
    static let shared = RemoteTokenManager(
        grant: { try await RemoteCommandClient.shared.requestToken($0) },
        otpCode: { try await InWeboOTP.shared.generateCode() }
    )

    /// Durée d'utilisation d'un jeton d'accès (valeur de `psa_car_controller`).
    static let lifetime: TimeInterval = 890

    /// Envoie le corps au point d'entrée des jetons et rend la réponse brute.
    typealias Grant = ([String: String]) async throws -> Data

    private let grant: Grant
    private let otpCode: () async throws -> String
    private let account: String
    private let now: () -> Date

    init(grant: @escaping Grant,
         otpCode: @escaping () async throws -> String,
         account: String = "remote-access-tokens",
         now: @escaping () -> Date = { Date() }) {
        self.grant = grant
        self.otpCode = otpCode
        self.account = account
        self.now = now
    }

    private var tokens: RemoteTokens? {
        KeychainStore.load(RemoteTokens.self, account: account)
    }

    func accessToken() async throws -> String {
        let current = tokens
        if let current, !current.accessToken.isEmpty, now().timeIntervalSince(current.obtainedAt) < Self.lifetime {
            return current.accessToken
        }
        if let refreshToken = current?.refreshToken, !refreshToken.isEmpty {
            do {
                return try await request(["grant_type": "refresh_token", "refresh_token": refreshToken],
                                         previousRefreshToken: refreshToken)
            } catch APIError.http(let code, _) where code == 400 || code == 401 {
                // Jeton de renouvellement refusé (il expire après environ 24 h) : nouvel OTP.
            } catch APIError.decoding {
                // Réponse sans jeton : même traitement.
            }
            // Les autres erreurs (réseau, serveur) remontent sans consommer d'OTP.
        }
        let code = try await otpCode()
        return try await request(["grant_type": "password", "password": code], previousRefreshToken: nil)
    }

    /// Le serveur MQTT a refusé le jeton : le prochain appel le renouvellera.
    func invalidateAccessToken() {
        guard var current = tokens else { return }
        current.accessToken = ""
        KeychainStore.save(current, account: account)
    }

    func clear() {
        KeychainStore.delete(account: account)
    }

    private func request(_ body: [String: String], previousRefreshToken: String?) async throws -> String {
        let data = try await grant(body)
        let response: Response
        do {
            response = try JSONDecoder().decode(Response.self, from: data)
        } catch {
            throw APIError.decoding(error)
        }
        KeychainStore.save(RemoteTokens(accessToken: response.accessToken,
                                        refreshToken: response.refreshToken ?? previousRefreshToken,
                                        obtainedAt: now()),
                           account: account)
        return response.accessToken
    }

    private struct Response: Decodable {
        let accessToken: String
        let refreshToken: String?

        enum CodingKeys: String, CodingKey {
            case accessToken = "access_token"
            case refreshToken = "refresh_token"
        }
    }
}
