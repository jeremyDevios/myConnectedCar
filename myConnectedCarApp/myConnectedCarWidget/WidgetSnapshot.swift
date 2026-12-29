import Foundation

/// Instantané des données véhicule lu par le widget.
/// ⚠️ DUPLIQUÉ de `myConnectedCarApp/Support/WidgetSnapshotStore.swift` — garder en phase.
struct WidgetSnapshot: Codable, Equatable {
    var vehicleName: String?
    var stateOfCharge: Double?
    var electricRangeKm: Double?
    var fuelLevel: Double?
    var fuelRangeKm: Double?
    var totalRangeKm: Double?
    var chargingStatusRaw: String?
    var isPlugged: Bool?
    var remainingChargeSeconds: Double?
    var chargingRateKmH: Int?
    var lastReportedAt: Date?

    var socProgress: Double {
        guard let stateOfCharge else { return 0 }
        return min(max(stateOfCharge / 100, 0), 1)
    }

    var fuelProgress: Double {
        guard let fuelLevel else { return 0 }
        return min(max(fuelLevel / 100, 0), 1)
    }

    var socPercent: Int { Int((stateOfCharge ?? 0).rounded()) }
    var fuelPercent: Int { Int((fuelLevel ?? 0).rounded()) }
    var isCharging: Bool { chargingStatusRaw == "InProgress" }
    /// La durée restante est relative à la remontée du véhicule, pas à l'affichage.
    var chargeEndDate: Date? {
        guard let lastReportedAt, let remainingChargeSeconds, remainingChargeSeconds > 0 else { return nil }
        return lastReportedAt.addingTimeInterval(remainingChargeSeconds)
    }

    var chargeStatusLabel: String {
        if isCharging { return "En charge" }
        if chargingStatusRaw == "Finished" { return "Chargé" }
        if isPlugged == true { return "Branché" }
        return "Débranché"
    }

    static let preview = WidgetSnapshot(
        vehicleName: "C5 PHEV",
        stateOfCharge: 73, electricRangeKm: 48,
        fuelLevel: 60, fuelRangeKm: 520, totalRangeKm: 568,
        chargingStatusRaw: "InProgress", isPlugged: true,
        remainingChargeSeconds: 3 * 3600 + 15 * 60, chargingRateKmH: 22,
        lastReportedAt: Date()
    )
}

enum WidgetSnapshotStore {
    static let suiteName = "group.app.vizualy.myConnectedCarApp"
    private static let snapshotKey = "widgetSnapshot"

    static func read() -> WidgetSnapshot? {
        guard let data = UserDefaults(suiteName: suiteName)?.data(forKey: snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }
}
