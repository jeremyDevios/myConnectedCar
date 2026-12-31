import Foundation

/// Configuration propre à une marque Stellantis (identifiants OAuth + endpoints).
/// On ne code ici que Citroën (véhicule de test) ; les autres marques suivront.
enum StellantisBrand {
    case citroen

    var authorizeURL: URL { URL(string: "https://idpcvs.citroen.com/am/oauth2/authorize")! }
    var tokenURL: URL { URL(string: "https://idpcvs.citroen.com/am/oauth2/access_token")! }
    var realm: String { "clientsB2CCitroen" }
    var urlScheme: String { "mymacsdk" }
    var scopes: String { "openid profile email" }
    var locale: String { "fr-FR" }
    var countryCode: String { "fr" }

    /// `mymacsdk://oauth2redirect/fr` — doit être déclaré en URL scheme dans Xcode.
    var redirectURI: String { "\(urlScheme)://oauth2redirect/\(countryCode)" }
}

enum AppConfig {
    static let brand: StellantisBrand = .citroen

    /// Base des endpoints « applications/cvs/v4 » (OTP, associations, droits).
    static let apiBaseURL = URL(string: "https://api.groupe-psa.com")!
    /// Base de l'API Connected Car v4 (véhicules, statut, trajets).
    static let connectedCarBaseURL = URL(string: "https://api.groupe-psa.com/connectedcar/v4")!

    /// URL du modèle 3D `.usdz` hébergé sur le serveur (chargé à la demande).
    /// `nil` tant qu'aucun modèle n'est hébergé → l'image officielle s'affiche.
    static let carModelURL: URL? = nil

    /// Attente maximale sans réponse du serveur (60 s par défaut sur iOS).
    static let requestTimeout: TimeInterval = 30

    static var clientID: String { Secrets.clientID }
    static var clientSecret: String { Secrets.clientSecret }

    /// `Authorization: Basic base64(client_id:client_secret)` pour le token endpoint.
    static var basicAuthHeader: String {
        let raw = "\(clientID):\(clientSecret)"
        return "Basic \(Data(raw.utf8).base64EncodedString())"
    }
}
