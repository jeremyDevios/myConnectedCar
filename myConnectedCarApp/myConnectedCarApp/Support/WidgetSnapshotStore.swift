import Foundation

/// Instantané minimal des données véhicule, partagé avec le widget via App Group.
/// Écrit par l'app après chaque rafraîchissement, lu par l'extension widget.
/// ⚠️ La structure est dupliquée côté widget (`myConnectedCarWidget/WidgetSnapshot.swift`)
/// car chaque target compile ses propres sources — garder les deux fichiers en phase.
struct WidgetSnapshot: Codable, Equatable {
    var vehicleName: String?
    var stateOfCharge: Double?        // % (0…100)
    var electricRangeKm: Double?
    var fuelLevel: Double?            // % (0…100)
    var fuelRangeKm: Double?
    var totalRangeKm: Double?
    var chargingStatusRaw: String?
    var isPlugged: Bool?
    var remainingChargeSeconds: Double?
    var chargingRateKmH: Int?
    var lastReportedAt: Date?
    var vehicleID: String?            // app uniquement (cache au lancement)
    var pictureURL: URL?              // app uniquement
}

enum WidgetSnapshotStore {
    /// App Group partagé entre l'app et l'extension widget.
    static let suiteName = "group.app.vizualy.myConnectedCarApp"
    private static let snapshotKey = "widgetSnapshot"

    static func write(_ snapshot: WidgetSnapshot) {
        guard let defaults = UserDefaults(suiteName: suiteName),
              let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: snapshotKey)
    }

    static func read() -> WidgetSnapshot? {
        guard let data = UserDefaults(suiteName: suiteName)?.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    static func clear() {
        UserDefaults(suiteName: suiteName)?.removeObject(forKey: snapshotKey)
    }
}
