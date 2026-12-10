import Foundation

/// Réponse de `GET /user/vehicles/{id}/alerts` (HAL).
struct Alerts: Decodable {
    let embedded: Embedded

    struct Embedded: Decodable {
        let alerts: [VehicleAlert]
    }

    enum CodingKeys: String, CodingKey {
        case embedded = "_embedded"
    }
}

struct VehicleAlert: Decodable, Identifiable {
    let id: String
    let active: Bool?
    let type: String?
    let startedAt: String?
}
