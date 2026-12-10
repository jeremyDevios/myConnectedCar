import Foundation

/// Réponse de `GET /user/vehicles`.
struct VehicleList: Decodable {
    let embedded: Embedded

    struct Embedded: Decodable {
        let vehicles: [Vehicle]
    }

    enum CodingKeys: String, CodingKey {
        case embedded = "_embedded"
    }
}

struct Vehicle: Decodable, Identifiable, Hashable {
    let id: String
    let vin: String
    let brand: String?
    /// Libellé du modèle (ex. « C5 Aircross »).
    let label: String?
    /// Motorisation (ex. « Hybrid »).
    let motorization: String?
    let pictures: [String]?

    /// Nom du modèle complet (ex. « C5 Aircross Hybrid »).
    var modelName: String {
        var parts: [String] = []
        if let label, !label.isEmpty { parts.append(label) }
        if let motorization, !motorization.isEmpty,
           !(label?.lowercased().contains(motorization.lowercased()) ?? false) {
            parts.append(motorization)
        }
        return parts.joined(separator: " ")
    }

    var displayName: String {
        let name = [brand, modelName].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        return name.isEmpty ? vin : name
    }
}
