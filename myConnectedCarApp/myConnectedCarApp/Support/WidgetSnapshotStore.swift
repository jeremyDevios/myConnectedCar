import Foundation

/// Instantané des données véhicule partagé avec le widget via App Group : écrit par l'app
/// après chaque rafraîchissement, lu par l'extension. Ce fichier est compilé dans les deux cibles.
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
    var vehicleID: String? = nil      // app uniquement (cache au lancement)
    var pictureURL: URL? = nil        // app uniquement

    /// Statut local : l'heure de fin prévue est passée sans nouvelle remontée.
    static let expectedFinished = "ExpectedFinished"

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

    /// Instantané tel qu'il doit s'afficher à `date` : un widget ne doit pas rester sur
    /// « En charge » après la fin prévue.
    func displayed(at date: Date) -> WidgetSnapshot {
        guard isCharging, let end = chargeEndDate, end <= date else { return self }
        var copy = self
        copy.chargingStatusRaw = Self.expectedFinished
        return copy
    }

    var chargeStatusLabel: String {
        if isCharging { return String(localized: "En charge") }
        if chargingStatusRaw == "Finished" { return String(localized: "Chargé") }
        if chargingStatusRaw == Self.expectedFinished { return String(localized: "Charge sans doute finie") }
        if isPlugged == true { return String(localized: "Branché") }
        return String(localized: "Débranché")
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
