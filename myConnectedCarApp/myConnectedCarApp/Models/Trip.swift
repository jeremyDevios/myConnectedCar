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

    var startedDate: Date? { ISO8601DateParser.parse(startedAt) }

    /// Vitesse moyenne en km/h, calculée depuis la distance et la durée : l'unité
    /// d'`avgSpeed` dépend du véhicule. À défaut, `avgSpeed` est supposé en km/h
    /// (cas constaté sur la C5 de test).
    var averageSpeedKmh: Double? {
        if let distance, let duration, distance > 0, duration > 0 {
            return distance / (duration / 3600)
        }
        return kinetic?.avgSpeed
    }
}

struct TripKinetic: Codable {
    /// Vitesse moyenne brute : m/s ou km/h selon le véhicule. Préférer `Trip.averageSpeedKmh`.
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
