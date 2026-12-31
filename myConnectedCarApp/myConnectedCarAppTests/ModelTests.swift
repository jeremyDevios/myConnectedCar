import Foundation
import Testing
@testable import myConnectedCarApp

@MainActor
struct DecodingTests {
    private func status(_ json: String) throws -> VehicleStatus {
        try JSONDecoder().decode(VehicleStatus.self, from: Data(json.utf8))
    }

    @Test func readsEnergiesAndIgnoresUnknownValues() throws {
        let value = try status("""
        {"energies":[
          {"type":"Electric","level":59,"autonomy":20,"extension":{"electric":{"charging":
            {"status":"SomethingNew","plugged":true,"remainingTime":"PT1H25M","type":"Partial"}}}},
          {"type":"Fuel","level":97,"autonomy":540,"extension":{"fuel":{"consumptions":{"total":259400}}}},
          {"type":"Hydrogen","level":1}]}
        """)

        #expect(value.stateOfCharge == 59)
        #expect(value.totalAutonomyKm == 560)
        #expect(value.totalFuelConsumedLiters == 2594)
        #expect(value.charging?.status == .unknown)
        #expect(value.charging?.remainingSeconds == 5100)
        #expect(value.chargingLimitPercent == 80)
    }

    /// Batterie vide, le serveur annonce parfois 100 % avec 0 km.
    @Test(arguments: [
        (#""level":100,"autonomy":0"#, "Disconnected", 0),
        (#""level":100,"autonomy":0"#, "InProgress", 0),
        (#""level":100,"autonomy":0"#, "Finished", 100),
        (#""level":100,"autonomy":45"#, "Disconnected", 100),
        (#""level":100"#, "Disconnected", 100),
        (#""level":4,"autonomy":0"#, "Disconnected", 4)
    ] as [(String, String, Double)])
    func emptyBatteryReportedAsFull(values: String, charging: String, expected: Double) throws {
        let value = try status("""
        {"energies":[{"type":"Electric",\(values),
          "extension":{"electric":{"charging":{"status":"\(charging)"}}}}]}
        """)
        #expect(value.stateOfCharge == expected)
    }

    @Test func batteryIsRedWhenLowAndBlueWhenHigh() {
        let red = BatteryPalette.components(level: 0)
        let blue = BatteryPalette.components(level: 1)
        #expect(BatteryPalette.components(level: 0.15) == red)
        #expect(BatteryPalette.components(level: 0.16) != red)
        #expect(BatteryPalette.components(level: 0.59) != blue)
        #expect(BatteryPalette.components(level: 0.60) == blue)
        #expect(red.red > red.blue && blue.blue > blue.red)
    }

    @Test(arguments: [
        (["Locked"], true), (["SuperLocked"], true), (["Unlocked"], false),
        (["DriverDoorUnlocked"], false), (["RearDoorsLocked"], nil)
    ] as [([String], Bool?)])
    func lockState(states: [String], expected: Bool?) throws {
        let json = try JSONSerialization.data(withJSONObject: ["doorsState": ["lockedStates": states]])
        let value = try JSONDecoder().decode(VehicleStatus.self, from: json)
        #expect(value.isLocked == expected)
    }

    @Test(arguments: [("PT3H15M30S", 11730.0), ("PT45M", 2700), ("P1DT2H", 93600), ("PT0S", 0)])
    func durations(text: String, seconds: Double) {
        #expect(ISO8601DurationParser.seconds(from: text) == seconds)
    }

    @Test func invalidDurationIsRejected() {
        #expect(ISO8601DurationParser.seconds(from: "3h") == nil)
    }

    @Test func tripStatistics() throws {
        let trips = try JSONDecoder().decode([Trip].self, from: Data("""
        [{"distance":10,"duration":600,"zeroEmissionRatio":100,
          "energyConsumptions":[{"type":"Electric","avgConsumption":20000}]},
         {"distance":30,"duration":1200,"zeroEmissionRatio":0,
          "energyConsumptions":[{"type":"Fuel","avgConsumption":600}]}]
        """.utf8))
        let stats = TripStats(trips)

        #expect(stats.distance == 40)
        #expect(abs((stats.fuelPer100 ?? 0) - 6) < 0.001)
        #expect(abs((stats.kwhPer100 ?? 0) - 20) < 0.001)
        #expect(stats.electricShare == 0.25)
        #expect(stats.averageSpeed == 80)
    }
}

@MainActor
struct WidgetSnapshotTests {
    private let reportedAt = Date(timeIntervalSince1970: 1_000_000)

    private var charging: WidgetSnapshot {
        WidgetSnapshot(chargingStatusRaw: "InProgress", isPlugged: true,
                       remainingChargeSeconds: 3600, lastReportedAt: reportedAt)
    }

    @Test func chargeEndIsRelativeToTheVehicleReport() {
        #expect(charging.chargeEndDate == reportedAt.addingTimeInterval(3600))
    }

    @Test func widgetStopsSayingChargingAfterTheExpectedEnd() {
        #expect(charging.displayed(at: reportedAt.addingTimeInterval(1800)).isCharging)

        let later = charging.displayed(at: reportedAt.addingTimeInterval(3601))
        #expect(!later.isCharging)
        #expect(later.chargingStatusRaw == WidgetSnapshot.expectedFinished)
    }
}
