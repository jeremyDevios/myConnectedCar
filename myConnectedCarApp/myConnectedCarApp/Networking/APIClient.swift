import Foundation

/// Lecture des données véhicule, découplée de l'implémentation réseau.
@MainActor
protocol APIClient {
    func vehicles() async throws -> [Vehicle]
    func status(vehicleID: String) async throws -> VehicleStatus
    func maintenance(vehicleID: String) async throws -> VehicleMaintenance
    func trips(vehicleID: String, since: String?) async throws -> [Trip]
    func alerts(vehicleID: String) async throws -> [VehicleAlert]
    func customerID() async throws -> String
}

extension APIClient {
    /// Trajets récents (par défaut les 90 derniers jours).
    func recentTrips(vehicleID: String, days: Double = 90) async throws -> [Trip] {
        let since = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-days * 24 * 3600))
        return try await trips(vehicleID: vehicleID, since: since)
    }
}

@MainActor
enum API {
    /// Client utilisé par l'app : API réelle, ou données de démo (builds Debug uniquement).
    static let client: any APIClient = {
        #if DEBUG
        if DemoMode.isEnabled { return DemoClient() }
        #endif
        return StellantisClient.shared
    }()
}
