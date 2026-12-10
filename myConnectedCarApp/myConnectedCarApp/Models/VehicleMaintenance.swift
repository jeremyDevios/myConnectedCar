import Foundation

/// Réponse de `GET /user/vehicles/{id}/maintenance`.
struct VehicleMaintenance: Decodable {
    let mileageBeforeMaintenance: Double?
    let daysBeforeMaintenance: Double?
    let updatedAt: String?
}
