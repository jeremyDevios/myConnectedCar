import Foundation

/// Jetons OAuth2 renvoyés par le token endpoint Stellantis.
struct OAuthTokens: Codable {
    var accessToken: String
    var refreshToken: String
    var expiresIn: Int?
    var idToken: String?

    /// Instant de réception (local), pour calculer l'expiration.
    var receivedAt: Date = Date()

    enum CodingKeys: String, CodingKey {
        case accessToken = "access_token"
        case refreshToken = "refresh_token"
        case expiresIn = "expires_in"
        case idToken = "id_token"
    }
}
