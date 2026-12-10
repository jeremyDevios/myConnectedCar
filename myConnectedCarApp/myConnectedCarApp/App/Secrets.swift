import Foundation

/// Lit les identifiants Stellantis depuis un plist **non versionné**
/// (`Support/Secrets.plist`), copié dans le bundle comme ressource.
/// Voir `Support/Secrets.example.plist` pour le format.
enum Secrets {
    static var clientID: String { value(for: "STELLANTIS_CLIENT_ID") }
    static var clientSecret: String { value(for: "STELLANTIS_CLIENT_SECRET") }

    private static func value(for key: String) -> String {
        guard let url = Bundle.main.url(forResource: "Secrets", withExtension: "plist"),
              let dict = NSDictionary(contentsOf: url) as? [String: String],
              let value = dict[key], !value.isEmpty else {
            return ""
        }
        return value
    }
}
