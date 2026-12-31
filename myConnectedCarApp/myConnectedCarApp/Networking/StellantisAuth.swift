import Foundation
import AuthenticationServices

enum StellantisAuthError: LocalizedError {
    case missingCode
    case missingRefreshToken
    case sessionExpired
    case cannotStart

    var errorDescription: String? {
        switch self {
        case .missingCode:
            return String(localized: "Le code d'autorisation n'a pas été retourné.")
        case .missingRefreshToken:
            return String(localized: "Aucun refresh token disponible, reconnectez-vous.")
        case .sessionExpired:
            return String(localized: "Session expirée. Reconnectez-vous à votre compte Citroën.")
        case .cannotStart:
            return String(localized: "Impossible d'ouvrir la page de connexion. Réessayez.")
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
    private var refreshTask: Task<OAuthTokens, Error>?

    /// Garde une référence forte au fournisseur de contexte (la session ne le retient pas).
    private let presentationContextProvider = PresentationContextProvider()

    private init() {
        reloadIfNeeded()
    }

    var isAuthenticated: Bool { tokens != nil }

    /// Relit le Keychain si les jetons manquent : un lancement en arrière-plan, écran
    /// verrouillé, peut avoir échoué à les lire sans que l'utilisateur soit déconnecté.
    func reloadIfNeeded() {
        guard tokens == nil else { return }
        tokens = KeychainStore.load(OAuthTokens.self, account: Self.tokenAccount)
        // Réécrit les jetons des versions précédentes avec l'accessibilité « arrière-plan ».
        persist()
    }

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
            // La continuation ne doit être reprise qu'une fois, même si l'échec du démarrage
            // est aussi signalé au rappel.
            var isResumed = false
            func finish(_ result: Result<String, Error>) {
                guard !isResumed else { return }
                isResumed = true
                continuation.resume(with: result)
            }
            let session = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: AppConfig.brand.urlScheme
            ) { callbackURL, error in
                if let error {
                    finish(.failure(error))
                    return
                }
                guard let callbackURL,
                      let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
                      let code = components.queryItems?.first(where: { $0.name == "code" })?.value,
                      !code.isEmpty else {
                    finish(.failure(StellantisAuthError.missingCode))
                    return
                }
                finish(.success(code))
            }
            session.presentationContextProvider = presentationContextProvider
            if !session.start() {
                finish(.failure(StellantisAuthError.cannotStart))
            }
        }
        let newTokens = try await tokenRequest([
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": AppConfig.brand.redirectURI
        ])
        // Un renouvellement encore en cours ne doit pas écraser les nouveaux jetons.
        refreshTask?.cancel()
        tokens = newTokens
        persist()
    }

    /// Coalesce simultaneous 401 responses into one refresh-token request.
    @discardableResult
    func refresh() async throws -> OAuthTokens {
        if let refreshTask {
            return try await refreshTask.value
        }

        guard let current = tokens, !current.refreshToken.isEmpty else {
            throw StellantisAuthError.missingRefreshToken
        }

        let task = Task { () -> OAuthTokens in
            NetworkDebugLog.shared.record("OAUTH token refresh started")
            do {
                let newTokens = try await tokenRequest([
                    "grant_type": "refresh_token",
                    "refresh_token": current.refreshToken
                ])
                try Task.checkCancellation() // Déconnexion pendant le renouvellement.
                tokens = newTokens
                persist()
                NetworkDebugLog.shared.record("OAUTH token refresh succeeded")
                return newTokens
            } catch {
                NetworkDebugLog.shared.record("OAUTH token refresh failed: \(error.localizedDescription)")
                throw error
            }
        }
        refreshTask = task
        defer { refreshTask = nil }
        return try await task.value
    }

    func logout() {
        refreshTask?.cancel()
        refreshTask = nil
        discardTokens()
    }

    // MARK: - Interne

    /// Les jetons de commande à distance appartiennent à la même session.
    private func discardTokens() {
        tokens = nil
        KeychainStore.delete(account: Self.tokenAccount)
        RemoteTokenManager.shared.clear()
    }

    private func tokenRequest(_ params: [String: String]) async throws -> OAuthTokens {
        var request = URLRequest(url: AppConfig.brand.tokenURL)
        request.httpMethod = "POST"
        request.timeoutInterval = AppConfig.requestTimeout
        request.setValue(AppConfig.basicAuthHeader, forHTTPHeaderField: "Authorization")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        var components = URLComponents()
        components.queryItems = params.map { URLQueryItem(name: $0.key, value: $0.value) }
        request.httpBody = components.percentEncodedQuery?.data(using: .utf8)

        let endpoint = NetworkDebugLog.endpoint(AppConfig.brand.tokenURL)
        NetworkDebugLog.shared.record("POST \(endpoint)")
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            NetworkDebugLog.shared.record("POST \(endpoint) → \(error.localizedDescription)")
            throw error
        }
        guard let http = response as? HTTPURLResponse else {
            NetworkDebugLog.shared.record("POST \(endpoint) → invalid response")
            throw APIError.invalidResponse
        }
        NetworkDebugLog.shared.record("POST \(endpoint) → HTTP \(http.statusCode)")
        guard (200..<300).contains(http.statusCode) else {
            let summary = NetworkDebugLog.bodySummary(data)
            NetworkDebugLog.shared.record("AUTH ERROR body: \(summary)")
            if isInvalidGrant(http.statusCode, data) {
                discardTokens()
                throw StellantisAuthError.sessionExpired
            }
            throw APIError.http(http.statusCode, summary)
        }
        do {
            return try JSONDecoder().decode(OAuthTokens.self, from: data)
        } catch {
            NetworkDebugLog.shared.record("AUTH DECODING ERROR: \(error.localizedDescription)")
            throw APIError.decoding(error)
        }
    }

    private func isInvalidGrant(_ statusCode: Int, _ data: Data) -> Bool {
        guard statusCode == 400 || statusCode == 401,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = object["error"] as? String else { return false }
        return error == "invalid_grant"
    }

    private func persist() {
        guard let tokens else { return }
        KeychainStore.save(tokens, account: Self.tokenAccount, availableInBackground: true)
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
