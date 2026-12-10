import Foundation

enum APIError: LocalizedError {
    case invalidResponse
    case http(Int, String)
    case decoding(Error)
    case notAuthenticated

    var errorDescription: String? {
        switch self {
        case .invalidResponse:
            return "Réponse invalide du serveur."
        case let .http(code, body):
            return "Erreur HTTP \(code). \(body)"
        case let .decoding(error):
            return "Impossible de lire la réponse : \(error.localizedDescription)"
        case .notAuthenticated:
            return "Non authentifié."
        }
    }
}
