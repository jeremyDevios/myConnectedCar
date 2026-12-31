import Foundation

enum APIError: LocalizedError {
    case invalidResponse
    /// Le corps sert au diagnostic : il ne doit jamais être montré tel quel à l'utilisateur.
    case http(Int, String)
    case decoding(Error)
    /// Message déjà destiné à l'utilisateur, sans donnée sensible.
    case message(String)
    case notAuthenticated

    var errorDescription: String? {
        switch self {
        case .invalidResponse, .decoding:
            return String(localized: "Réponse inattendue du serveur.")
        case let .http(code, _):
            switch code {
            case 401, 403: return String(localized: "Accès refusé par Citroën (\(code)).")
            case 404: return String(localized: "Information introuvable.")
            case 429: return String(localized: "Trop de demandes. Réessayez dans quelques minutes.")
            case 500...599: return String(localized: "Service Citroën indisponible (\(code)).")
            default: return String(localized: "Erreur du serveur (\(code)).")
            }
        case let .message(text):
            return text
        case .notAuthenticated:
            return String(localized: "Non authentifié.")
        }
    }
}

extension Error {
    /// Message compréhensible, sans domaine ni code technique.
    var userMessage: String {
        switch (self as? URLError)?.code {
        case .notConnectedToInternet?, .networkConnectionLost?, .dataNotAllowed?:
            return String(localized: "Pas de connexion Internet.")
        case .timedOut?:
            return String(localized: "Le service Citroën met trop de temps à répondre.")
        case .some:
            return String(localized: "Le service Citroën est injoignable.")
        case nil:
            return localizedDescription
        }
    }

    /// Refus persistant malgré le renouvellement du jeton : seule une reconnexion peut aider.
    var isAccessDenied: Bool {
        if case APIError.http(401, _) = self { return true }
        if case APIError.http(403, _) = self { return true }
        return false
    }

    /// `URLSession` signale une annulation par `URLError.cancelled`, pas par `CancellationError`.
    var isCancellation: Bool {
        self is CancellationError || (self as? URLError)?.code == .cancelled
    }
}
