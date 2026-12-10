import Foundation

/// Réponse de `GET /user/vehicles/{id}/trips` (HAL, paginée via `_links`).
struct Trips: Decodable {
    let embedded: Embedded
    let links: Links?

    struct Embedded: Decodable {
        let trips: [Trip]
    }

    struct Links: Decodable {
        let next: Link?
        let last: Link?
    }

    struct Link: Decodable {
        let href: String?
    }

    enum CodingKeys: String, CodingKey {
        case embedded = "_embedded"
        case links = "_links"
    }
}

struct Trip: Codable {
    let id: String?
    /// Distance en km.
    let distance: Double?
    /// Durée en secondes.
    let duration: Double?
    let startedAt: String?
    let stoppedAt: String?
    let zeroEmissionRatio: Double?
    let kinetic: TripKinetic?
    let energyConsumptions: [TripEnergyConsumption]?

    var identifier: String { id ?? "\(startedAt ?? "")-\(distance ?? 0)" }

    var startedDate: Date? {
        guard let startedAt else { return nil }
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: startedAt) { return date }
        let whole = ISO8601DateFormatter()
        whole.formatOptions = [.withInternetDateTime]
        return whole.date(from: startedAt)
    }
}

struct TripKinetic: Codable {
    /// Vitesse moyenne en m/s (×3,6 → km/h).
    let avgSpeed: Double?
    /// Vitesse max en km/h.
    let maxSpeed: Double?
}

struct TripEnergyConsumption: Codable {
    /// "Electric" ou "Fuel".
    let type: String?
    let consumption: Double?
    let avgConsumption: Double?
}
