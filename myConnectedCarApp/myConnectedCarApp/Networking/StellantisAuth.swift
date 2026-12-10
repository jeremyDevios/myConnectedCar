import Foundation
import AuthenticationServices

enum StellantisAuthError: LocalizedError {
    case missingCode
    case missingRefreshToken

    var errorDescription: String? {
        switch self {
        case .missingCode:
            return "Le code d'autorisation n'a pas été retourné."
        case .missingRefreshToken:
            return "Aucun refresh token disponible, reconnectez-vous."
        }
    }
}

/// Gère l'authentification OAuth2 Stellantis (Citroën) : connexion via
/// `ASWebAuthenticationSession`, échange du code, rafraîchissement, stockage Keychain.
@MainActor
final class StellantisAuth {
    static let shared = StellantisAuth()
    private static let tokenAccount = "stellantis-oauth-tokens"

    private(set) var tokens: OAuthTokens?

    /// Garde une référence forte au fournisseur de contexte (la session ne le retient pas).
    private let presentationContextProvider = PresentationContextProvider()

    private init() {
        tokens = KeychainStore.load(OAuthTokens.self, account: Self.tokenAccount)
    }

    var isAuthenticated: Bool { tokens != nil }

    /// URL d'autorisation (page de login Gigya + consentement ForgeRock).
    func authorizeURL() -> URL {
        var components = URLComponents(url: AppConfig.brand.authorizeURL, resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: AppConfig.clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: AppConfig.brand.redirectURI),
            URLQueryItem(name: "scope", value: AppConfig.brand.scopes),
            URLQueryItem(name: "locale", value: AppConfig.brand.locale)
        ]
        return components.url!
    }

    /// Ouvre la feuille d'authentification système et récupère le code.
    func authenticate() async throws {
        let url = authorizeURL()
        let code: String = try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: AppConfig.brand.urlScheme
            ) { callbackURL, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let callbackURL,
                      let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
                      let code = components.queryItems?.first(where: { $0.name == "code" })?.value,
                      !code.isEmpty else {
                    continuation.resume(throwing: StellantisAuthError.missingCode)
                    return
                }
                continuation.resume(returning: code)
            }
            session.presentationContextProvider = presentationContextProvider
            session.start()
        }
        tokens = try await tokenRequest([
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": AppConfig.brand.redirectURI
        ])
        persist()
    }

    /// Rafraîchit l'access token. Les tokens sont stockés à chaque rotation.
    @discardableResult
    func refresh() async throws -> OAuthTokens {
        guard let current = tokens, !current.refreshToken.isEmpty else {
            throw StellantisAuthError.missingRefreshToken
        }
        let newTokens = try await tokenRequest([
            "grant_type": "refresh_token",
            "refresh_token": current.refreshToken
        ])
        tokens = newTokens
        persist()
        return newTokens
    }

    func logout() {
        tokens = nil
        KeychainStore.delete(account: Self.tokenAccount)
    }

    // MARK: - Interne

    private func tokenRequest(_ params: [String: String]) async throws -> OAuthTokens {
        var request = URLRequest(url: AppConfig.brand.tokenURL)
        request.httpMethod = "POST"
        request.setValue(AppConfig.basicAuthHeader, forHTTPHeaderField: "Authorization")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var components = URLComponents()
        components.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        request.httpBody = components.percentEncodedQuery?.data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw APIError.http((response as? HTTPURLResponse)?.statusCode ?? -1,
                                String(data: data, encoding: .utf8) ?? "")
        }
        return try JSONDecoder().decode(OAuthTokens.self, from: data)
    }

    private func persist() {
        guard let tokens else { return }
        KeychainStore.save(tokens, account: Self.tokenAccount)
    }
}

// MARK: - Contexte de présentation (ASWebAuthenticationSession)

/// `ASWebAuthenticationPresentationContextProviding` exige `NSObject` :
/// on l'isole dans un petit objet dédié plutôt que d'imposer `NSObject` au singleton.
final class PresentationContextProvider: NSObject, ASWebAuthenticationPresentationContextProviding {
    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        #if canImport(UIKit)
        // Une app SwiftUI au premier plan a toujours une scène de fenêtre active.
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        if let window = scene?.windows.first(where: \.isKeyWindow) ?? scene?.windows.first {
            return window
        }
        preconditionFailure("Aucune fenêtre disponible pour présenter l'authentification.")
        #else
        fatalError("ASWebAuthenticationSession n'est pas configuré pour cette plateforme.")
        #endif
    }
}
