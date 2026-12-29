import Foundation
import Observation
#if canImport(WidgetKit)
import WidgetKit
#endif

enum DashboardError: LocalizedError {
    case noVehicle

    var errorDescription: String? {
        switch self {
        case .noVehicle:
            return String(localized: "Aucun véhicule associé à ce compte.")
        }
    }
}

enum DashboardSyncState: Equatable {
    case idle
    case loading
    case success(Date)
    case failure(String)
}

/// État de l'app : authentification + données véhicule exposées aux vues.
@MainActor
@Observable
final class DashboardModel {
    private(set) var isAuthenticated: Bool
    private(set) var isLoading = false
    private(set) var syncState: DashboardSyncState = .idle
    private(set) var lastSyncAttemptAt: Date?
    private(set) var secondaryWarnings: [String] = []

    private(set) var vehicleID: String?
    private(set) var vehicleName: String?
    private(set) var brand: String?
    private(set) var model: String?
    private(set) var vin: String?
    private(set) var customerID: String?
    private(set) var pictureURL: URL?
    private(set) var stateOfCharge: Double?
    private(set) var electricRange: Double?
    private(set) var fuelLevel: Double?
    private(set) var fuelRange: Double?
    private(set) var totalRange: Double?
    private(set) var chargingStatus: ChargingStatus?
    private(set) var isPlugged: Bool?
    private(set) var remainingChargeSeconds: TimeInterval?
    private(set) var chargingRate: Int?
    private(set) var chargingMode: String?
    private(set) var batteryHealthCapacity: Double?
    private(set) var outsideTemperature: Double?
    private(set) var mileage: Double?
    private(set) var isPreconditioningActive: Bool?
    private(set) var serviceBatteryVoltage: Double?
    private(set) var chargingLimitPercent: Int?
    private(set) var isLocked: Bool?
    private(set) var areDoorsClosed: Bool?
    private(set) var isAlarmActive: Bool?
    private(set) var isEngineOn: Bool?
    private(set) var mileageBeforeMaintenance: Double?
    private(set) var daysBeforeMaintenance: Double?
    private(set) var lastTripDistance: Double?
    private(set) var lastTripDuration: TimeInterval?
    private(set) var lastTripAvgSpeed: Double?
    private(set) var lastTripConsumption: Double?
    private(set) var lastTripFuelConsumption: Double?
    private(set) var totalFuelConsumedLiters: Double?
    private(set) var instantFuelConsumption: Double?
    private(set) var activeAlertsCount: Int?
    private(set) var latitude: Double?
    private(set) var longitude: Double?
    /// Date à laquelle le véhicule a réellement remonté son statut (vérité du « Mis à jour »).
    private(set) var lastReportedAt: Date?

    /// Incrémenté à chaque récupération réussie → redéclenche l'animation des jauges.
    private(set) var refreshCount = 0

    var errorMessage: String?

    init() {
        isAuthenticated = StellantisAuth.shared.isAuthenticated
        // Restaure la dernière date de remontée connue, affichée avant le 1er fetch.
        lastReportedAt = WidgetSnapshotStore.read()?.lastReportedAt
    }

    var socProgress: Double {
        guard let soc = stateOfCharge else { return 0 }
        return min(max(soc / 100, 0), 1)
    }

    var socPercent: Int { Int((stateOfCharge ?? 0).rounded()) }
    var isCharging: Bool { chargingStatus == .inProgress }

    // MARK: - Énergie (panneau « Niveaux d'énergie »)

    /// Niveau de carburant normalisé (0…1).
    var fuelProgress: Double {
        guard let fuelLevel else { return 0 }
        return min(max(fuelLevel / 100, 0), 1)
    }

    var fuelPercent: Int { Int((fuelLevel ?? 0).rounded()) }

    /// Autonomie électrique « pleine », déduite linéairement du niveau %.
    var fullElectricRange: Double? {
        guard let electricRange else { return nil }
        guard let soc = stateOfCharge, soc > 0 else { return electricRange }
        return electricRange / (soc / 100)
    }

    /// Autonomie thermique « pleine », déduite linéairement du niveau %.
    var fullFuelRange: Double? {
        guard let fuelRange else { return nil }
        guard let level = fuelLevel, level > 0 else { return fuelRange }
        return fuelRange / (level / 100)
    }

    /// Dénominateur de la barre d'autonomie : pleine électrique + pleine essence.
    var totalFullRange: Double? {
        switch (fullElectricRange, fullFuelRange) {
        case let (e?, f?): return e + f
        case let (e?, nil): return e
        case let (nil, f?): return f
        case (nil, nil): return nil
        }
    }

    /// Fraction (0…1) de la barre occupée par l'essence.
    var fuelAutonomyFraction: Double {
        guard let fuelRange, let total = totalFullRange, total > 0 else { return 0 }
        return min(max(fuelRange / total, 0), 1)
    }

    /// Fraction (0…1) de la barre occupée par l'électrique.
    var electricAutonomyFraction: Double {
        guard let electricRange, let total = totalFullRange, total > 0 else { return 0 }
        return min(max(electricRange / total, 0), 1)
    }

    /// Kilométrage total estimé à partir du carburant consommé,
    /// avec une consommation fixe de 6 L/100 km.
    var estimatedTotalKilometers: Double? {
        guard let liters = totalFuelConsumedLiters else { return nil }
        return liters / 6.0 * 100
    }

    func login() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            try await StellantisAuth.shared.authenticate()
            isAuthenticated = true
            isLoading = false
            syncState = .idle
            errorMessage = nil
            await load()
        } catch {
            isAuthenticated = StellantisAuth.shared.isAuthenticated
            failSync(error, context: "Connexion")
        }
    }

    func load() async {
        guard !isLoading else {
            NetworkDebugLog.shared.record("REFRESH ignored: another refresh is already running")
            return
        }

        isLoading = true
        syncState = .loading
        lastSyncAttemptAt = Date()
        errorMessage = nil
        secondaryWarnings = []
        NetworkDebugLog.shared.record("REFRESH started")
        defer {
            isLoading = false
            NetworkDebugLog.shared.record("REFRESH finished: \(syncState)")
        }

        do {
            let vehicles = try await StellantisClient.shared.vehicles()
            guard let vehicle = vehicles.first else {
                failSync(DashboardError.noVehicle, context: "Véhicules")
                return
            }
            vehicleID = vehicle.id
            vehicleName = vehicle.displayName
            brand = vehicle.brand
            model = vehicle.modelName
            vin = vehicle.vin
            pictureURL = vehicle.pictures?.first.flatMap { URL(string: $0) }

            let status = try await StellantisClient.shared.status(vehicleID: vehicle.id)
            apply(status)

            try await loadSecondaryData(vehicleID: vehicle.id)

            refreshCount += 1
            errorMessage = nil
            syncState = .success(Date())
            publishWidgetSnapshot()
        } catch is CancellationError {
            syncState = .failure("Actualisation annulée.")
            NetworkDebugLog.shared.record("REFRESH cancelled")
        } catch {
            failSync(error, context: "Actualisation")
        }
    }

    private func loadSecondaryData(vehicleID: String) async throws {
        async let maintenance = StellantisClient.shared.maintenance(vehicleID: vehicleID)
        async let trips = StellantisClient.shared.recentTrips(vehicleID: vehicleID)
        async let alerts = StellantisClient.shared.alerts(vehicleID: vehicleID)
        async let customer = StellantisClient.shared.customerID()

        do {
            let value = try await maintenance
            mileageBeforeMaintenance = value.mileageBeforeMaintenance
            daysBeforeMaintenance = value.daysBeforeMaintenance
        } catch {
            try recordSecondaryWarning("Entretien", error)
        }

        do {
            let values = try await trips
            let latest = values.sorted {
                ($0.startedDate ?? .distantPast) > ($1.startedDate ?? .distantPast)
            }.first
            if let latest {
                lastTripDistance = latest.distance
                lastTripDuration = latest.duration
                lastTripAvgSpeed = latest.kinetic?.avgSpeed.map { $0 * 3.6 }
                lastTripConsumption = latest.energyConsumptions?.first { $0.type == "Electric" }?.avgConsumption
                lastTripFuelConsumption = latest.energyConsumptions?.first { $0.type == "Fuel" }?.avgConsumption
            }
        } catch {
            try recordSecondaryWarning("Trajets", error)
        }

        do {
            activeAlertsCount = try await alerts.filter { $0.active == true }.count
        } catch {
            try recordSecondaryWarning("Alertes", error)
        }

        do {
            customerID = try await customer
        } catch {
            try recordSecondaryWarning("Commandes à distance", error)
        }
    }

    private func recordSecondaryWarning(_ context: String, _ error: Error) throws {
        if error is CancellationError || isSessionExpired(error) {
            throw error
        }
        let description = error.localizedDescription
        secondaryWarnings.append("\(context) : \(description)")
        NetworkDebugLog.shared.record("WARNING \(context): \(description)")
    }

    private func failSync(_ error: Error, context: String) {
        let description = error.localizedDescription
        errorMessage = description
        syncState = .failure(description)
        if isSessionExpired(error) {
            StellantisAuth.shared.logout()
            isAuthenticated = false
        }
        NetworkDebugLog.shared.record("ERROR \(context): \(description)")
    }

    private func isSessionExpired(_ error: Error) -> Bool {
        if case StellantisAuthError.sessionExpired = error { return true }
        if case StellantisAuthError.missingRefreshToken = error { return true }
        return false
    }

    /// Applique un statut véhicule aux propriétés exposées (utilisé par `load` et le refresh widget).
    private func apply(_ status: VehicleStatus) {
        lastReportedAt = status.reportedAt
        stateOfCharge = status.stateOfCharge
        electricRange = status.electricRangeKm
        fuelLevel = status.fuelLevel
        fuelRange = status.fuelRangeKm
        totalRange = status.totalAutonomyKm
        chargingStatus = status.charging?.status
        isPlugged = status.charging?.plugged
        remainingChargeSeconds = status.charging?.remainingSeconds
        chargingRate = status.charging?.chargingRate
        chargingMode = status.charging?.chargingMode
        batteryHealthCapacity = status.batteryHealth?.capacity
        outsideTemperature = status.outsideTemperature
        mileage = status.mileageKm
        isPreconditioningActive = status.isPreconditioningActive
        serviceBatteryVoltage = status.serviceBatteryVoltage
        chargingLimitPercent = status.chargingLimitPercent
        isLocked = status.isLocked
        areDoorsClosed = status.areDoorsClosed
        isAlarmActive = status.isAlarmActive
        isEngineOn = status.isEngineOn
        totalFuelConsumedLiters = status.totalFuelConsumedLiters
        instantFuelConsumption = status.instantFuelConsumption
        if let c = status.coordinate {
            latitude = c.latitude
            longitude = c.longitude
        }
    }

    /// Instantané minimal partagé avec le widget.
    private var widgetSnapshot: WidgetSnapshot {
        WidgetSnapshot(
            vehicleName: vehicleName,
            stateOfCharge: stateOfCharge,
            electricRangeKm: electricRange,
            fuelLevel: fuelLevel,
            fuelRangeKm: fuelRange,
            totalRangeKm: totalRange,
            chargingStatusRaw: chargingStatus?.rawValue,
            isPlugged: isPlugged,
            remainingChargeSeconds: remainingChargeSeconds,
            chargingRateKmH: chargingRate,
            lastReportedAt: lastReportedAt
        )
    }

    /// Identifiant du widget (à garder en phase avec `VehicleStatusWidget.kind`).
    private static let widgetKind = "VehicleStatusWidget"

    /// Écrit l'instantané partagé puis demande au widget de recharger sa timeline.
    private func publishWidgetSnapshot() {
        WidgetSnapshotStore.write(widgetSnapshot)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: Self.widgetKind)
        #endif
    }

    /// Rafraîchissement léger (véhicule + statut) pour le widget en arrière-plan.
    /// N'échoue jamais bruyamment : en cas d'erreur, l'instantané précédent est conservé.
    func refreshStatusForWidget() async {
        guard StellantisAuth.shared.isAuthenticated, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        NetworkDebugLog.shared.record("BACKGROUND REFRESH started")
        do {
            let vehicles = try await StellantisClient.shared.vehicles()
            guard let vehicle = vehicles.first else {
                NetworkDebugLog.shared.record("BACKGROUND REFRESH: no vehicle")
                return
            }
            if vehicleID == nil {
                vehicleID = vehicle.id
                vehicleName = vehicle.displayName
                brand = vehicle.brand
                model = vehicle.modelName
                vin = vehicle.vin
                pictureURL = vehicle.pictures?.first.flatMap { URL(string: $0) }
            }
            let status = try await StellantisClient.shared.status(vehicleID: vehicle.id)
            apply(status)
            refreshCount += 1
            lastSyncAttemptAt = Date()
            syncState = .success(Date())
            errorMessage = nil
            publishWidgetSnapshot()
        } catch {
            lastSyncAttemptAt = Date()
            failSync(error, context: "Arrière-plan")
        }
    }

    func logout() {
        StellantisAuth.shared.logout()
        isAuthenticated = false
        vehicleID = nil
        vehicleName = nil
        brand = nil
        model = nil
        vin = nil
        customerID = nil
        pictureURL = nil
        stateOfCharge = nil
        electricRange = nil
        fuelLevel = nil
        fuelRange = nil
        totalRange = nil
        chargingStatus = nil
        isPlugged = nil
        remainingChargeSeconds = nil
        chargingRate = nil
        chargingMode = nil
        batteryHealthCapacity = nil
        outsideTemperature = nil
        mileage = nil
        isPreconditioningActive = nil
        serviceBatteryVoltage = nil
        chargingLimitPercent = nil
        isLocked = nil
        areDoorsClosed = nil
        isAlarmActive = nil
        isEngineOn = nil
        mileageBeforeMaintenance = nil
        daysBeforeMaintenance = nil
        lastTripDistance = nil
        lastTripDuration = nil
        lastTripAvgSpeed = nil
        lastTripConsumption = nil
        lastTripFuelConsumption = nil
        totalFuelConsumedLiters = nil
        instantFuelConsumption = nil
        activeAlertsCount = nil
        latitude = nil
        longitude = nil
        refreshCount = 0
        lastReportedAt = nil
        lastSyncAttemptAt = nil
        syncState = .idle
        secondaryWarnings = []
        errorMessage = nil
        WidgetSnapshotStore.clear()
    }
}
