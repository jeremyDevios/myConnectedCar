import Foundation
import Network
import Observation
import AuthenticationServices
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
    /// `needsLogin` : réessayer ne suffirait pas, il faut se reconnecter au compte.
    case failure(String, needsLogin: Bool = false)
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
    /// Programmes de préchauffage à renvoyer avec chaque commande de clim.
    private(set) var preconditioningPrograms: [PreconditioningProgram]?
    private(set) var serviceBatteryLevel: Double?
    private(set) var chargingLimitPercent: Int?
    private(set) var isLocked: Bool?
    private(set) var areDoorsClosed: Bool?
    private(set) var isAlarmActive: Bool?
    private(set) var isEngineOn: Bool?
    private(set) var mileageBeforeMaintenance: Double?
    private(set) var daysBeforeMaintenance: Double?
    private(set) var lastTrip: Trip?
    /// Moyenne L/100 km des trajets des 90 derniers jours.
    private(set) var recentFuelAverage: Double?
    private(set) var totalFuelConsumedLiters: Double?
    private(set) var instantFuelConsumption: Double?
    private(set) var activeAlertsCount: Int?
    private(set) var latitude: Double?
    private(set) var longitude: Double?
    /// Date à laquelle le véhicule a réellement remonté son statut (vérité du « Mis à jour »).
    private(set) var lastReportedAt: Date?

    var errorMessage: String?

    /// Données affichables, issues du cache ou d'une synchronisation.
    var hasData: Bool { stateOfCharge != nil || fuelLevel != nil }

    private let client: any APIClient
    private var loadTask: Task<Void, Never>?
    /// Une reconnexion est en cours : aucune synchronisation ne doit utiliser les anciens jetons.
    private var isLoggingIn = false
    /// La dernière synchronisation a échoué, en tout ou partie, faute de réseau.
    private var failedOnNetwork = false

    static var syncInterval: TimeInterval { DemoMode.syncInterval ?? 15 * 60 }
    /// En deçà, un retour au premier plan ne relance pas de synchronisation.
    private static let minimumResyncDelay: TimeInterval = 60

    init(client: (any APIClient)? = nil) {
        self.client = client ?? API.client
        isAuthenticated = DemoMode.isEnabled || StellantisAuth.shared.isAuthenticated
        if isAuthenticated, !DemoMode.isEnabled { restoreCachedSnapshot() }
    }

    /// Affiche immédiatement les dernières valeurs connues, avant la première synchronisation.
    private func restoreCachedSnapshot() {
        guard let cached = WidgetSnapshotStore.read() else { return }
        vehicleID = cached.vehicleID
        vehicleName = cached.vehicleName
        pictureURL = cached.pictureURL
        stateOfCharge = cached.stateOfCharge
        electricRange = cached.electricRangeKm
        fuelLevel = cached.fuelLevel
        fuelRange = cached.fuelRangeKm
        totalRange = cached.totalRangeKm
        lastReportedAt = cached.lastReportedAt
        // L'état de charge n'est pas restauré : périmé, il serait trompeur.
    }

    func refreshAuthentication() {
        guard !DemoMode.isEnabled, !isLoading, !isAuthenticated else { return }
        StellantisAuth.shared.reloadIfNeeded()
        isAuthenticated = StellantisAuth.shared.isAuthenticated
        if isAuthenticated { restoreCachedSnapshot() }
    }

    var socProgress: Double {
        guard let soc = stateOfCharge else { return 0 }
        return min(max(soc / 100, 0), 1)
    }

    var socPercent: Int { Int((stateOfCharge ?? 0).rounded()) }
    var isCharging: Bool { chargingStatus == .inProgress }

    /// Fin de charge estimée. La durée restante est relative à la remontée du véhicule.
    var chargeEndDate: Date? {
        guard isCharging, let lastReportedAt, let remainingChargeSeconds, remainingChargeSeconds > 0 else { return nil }
        return lastReportedAt.addingTimeInterval(remainingChargeSeconds)
    }

    var climateReport: ClimateReport {
        ClimateReport(isActive: isPreconditioningActive, reportedAt: lastReportedAt)
    }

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

    func login() async {
        guard !isLoading else { return }
        if DemoMode.isEnabled {
            isAuthenticated = true
            return
        }
        errorMessage = nil
        isLoading = true
        defer { isLoading = false }
        isLoggingIn = true
        defer { isLoggingIn = false }
        do {
            try await StellantisAuth.shared.authenticate()
            isLoggingIn = false
            isAuthenticated = true
            isLoading = false
            syncState = .idle
            errorMessage = nil
            await load()
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            errorMessage = nil // Fermer la page de connexion n'est pas une erreur.
        } catch {
            isAuthenticated = StellantisAuth.shared.isAuthenticated
            failSync(error, context: "Connexion")
        }
    }

    /// Synchronise maintenant si nécessaire, puis toutes les 15 min tant que la tâche vit
    /// (app au premier plan). iOS gère les réveils en arrière-plan, voir `MyApp`.
    func runAutoSync() async {
        if !failedOnNetwork, let last = lastSyncAttemptAt,
           Date().timeIntervalSince(last) < Self.minimumResyncDelay {
            NetworkDebugLog.shared.record("AUTO SYNC: données récentes, pas de synchronisation")
        } else {
            await load()
        }
        while !Task.isCancelled {
            let elapsed = Date().timeIntervalSince(lastSyncAttemptAt ?? .distantPast)
            do {
                try await Task.sleep(for: .seconds(max(1, Self.syncInterval - elapsed)))
            } catch {
                return
            }
            // Une synchronisation manuelle a pu avoir lieu pendant l'attente.
            let sinceLast = Date().timeIntervalSince(lastSyncAttemptAt ?? .distantPast)
            guard isAuthenticated else { return }
            if sinceLast >= Self.syncInterval - 1 { await load() }
        }
    }

    /// Relance la synchronisation dès que le réseau revient, si elle avait échoué faute de
    /// connexion. Vit aussi longtemps que la tâche appelante (app au premier plan).
    func resyncWhenNetworkReturns() async {
        guard !DemoMode.isEnabled else { return }
        let monitor = NWPathMonitor()
        var wasOffline = false
        for await path in monitor {
            guard path.status == .satisfied else {
                wasOffline = true
                continue
            }
            guard wasOffline else { continue }
            wasOffline = false
            do {
                // Le réseau est souvent annoncé un peu avant d'être utilisable.
                try await Task.sleep(for: .seconds(1))
            } catch {
                return
            }
            await loadTask?.value
            guard !Task.isCancelled else { return }
            if failedOnNetwork { await load() }
        }
    }

    /// Action du bandeau d'échec : se reconnecter si l'accès est refusé, sinon réessayer.
    func recoverFromFailure() async {
        if case .failure(_, needsLogin: true) = syncState {
            await login()
        } else {
            await load()
        }
    }

    /// Lance une synchronisation, ou attend celle déjà en cours. Le travail vit dans sa propre
    /// tâche : la vue appelante peut disparaître ou relâcher le geste sans l'interrompre.
    func load() async {
        guard !isLoggingIn else { return }
        if let loadTask {
            await loadTask.value
            return
        }
        let task = Task { await performLoad() }
        loadTask = task
        await task.value
    }

    private func performLoad() async {
        isLoading = true
        syncState = .loading
        lastSyncAttemptAt = Date()
        failedOnNetwork = false
        errorMessage = nil
        secondaryWarnings = []
        NetworkDebugLog.shared.record("REFRESH started")
        defer {
            // Une tâche annulée (déconnexion) ne doit pas toucher à l'état de la suivante.
            if !Task.isCancelled {
                loadTask = nil
                isLoading = false
            }
            NetworkDebugLog.shared.record("REFRESH finished")
        }

        do {
            let vehicles = try await client.vehicles()
            try Task.checkCancellation()
            guard let vehicle = vehicles.first else {
                failSync(DashboardError.noVehicle, context: "Véhicules")
                return
            }
            apply(vehicle)

            let status = try await client.status(vehicleID: vehicle.id)
            try Task.checkCancellation()
            apply(status)
            publishWidgetSnapshot()

            try await loadSecondaryData(vehicleID: vehicle.id)
            try Task.checkCancellation()

            errorMessage = nil
            syncState = .success(Date())
        } catch where error.isCancellation {
            if !Task.isCancelled { syncState = .idle }
            NetworkDebugLog.shared.record("REFRESH cancelled")
        } catch {
            if !Task.isCancelled { failSync(error, context: "Actualisation") }
        }
    }

    private func apply(_ vehicle: Vehicle) {
        vehicleID = vehicle.id
        vehicleName = vehicle.displayName
        brand = vehicle.brand
        model = vehicle.modelName
        vin = vehicle.vin
        pictureURL = vehicle.pictures?.first.flatMap { URL(string: $0) }
    }

    private func loadSecondaryData(vehicleID: String) async throws {
        async let maintenance = client.maintenance(vehicleID: vehicleID)
        async let trips = client.recentTrips(vehicleID: vehicleID)
        async let alerts = client.alerts(vehicleID: vehicleID)
        async let customer = client.customerID()

        do {
            let value = try await maintenance
            try Task.checkCancellation()
            mileageBeforeMaintenance = value.mileageBeforeMaintenance
            daysBeforeMaintenance = value.daysBeforeMaintenance
        } catch {
            try recordSecondaryWarning(String(localized: "Entretien"), error)
        }

        do {
            let values = try await trips
            try Task.checkCancellation()
            lastTrip = values.max { ($0.startedDate ?? .distantPast) < ($1.startedDate ?? .distantPast) }
            recentFuelAverage = TripStats(values).fuelPer100
        } catch {
            try recordSecondaryWarning(String(localized: "Trajets"), error)
        }

        do {
            let values = try await alerts
            try Task.checkCancellation()
            activeAlertsCount = values.filter { $0.active == true }.count
        } catch {
            try recordSecondaryWarning(String(localized: "Alertes"), error)
        }

        do {
            let value = try await customer
            try Task.checkCancellation()
            customerID = value
        } catch {
            try recordSecondaryWarning(String(localized: "Commandes à distance"), error)
        }
    }

    private func recordSecondaryWarning(_ context: String, _ error: Error) throws {
        if error.isCancellation || isSessionExpired(error) {
            throw error
        }
        if error is URLError { failedOnNetwork = true }
        secondaryWarnings.append(String(localized: "\(context) : \(error.userMessage)"))
        NetworkDebugLog.shared.record("WARNING \(context): \(error.localizedDescription)")
    }

    private func failSync(_ error: Error, context: String) {
        errorMessage = error.userMessage
        syncState = .failure(error.userMessage, needsLogin: error.isAccessDenied)
        failedOnNetwork = error is URLError
        if isSessionExpired(error) {
            StellantisAuth.shared.logout()
            isAuthenticated = false
            clearWidget() // Des données d'une session expirée ne doivent pas rester affichées.
        }
        NetworkDebugLog.shared.record("ERROR \(context): \(error.localizedDescription)")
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
        preconditioningPrograms = status.preconditioningPrograms
        serviceBatteryLevel = status.serviceBatteryLevel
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
            lastReportedAt: lastReportedAt,
            vehicleID: vehicleID,
            pictureURL: pictureURL
        )
    }

    /// Identifiant du widget (à garder en phase avec `VehicleStatusWidget.kind`).
    private static let widgetKind = "VehicleStatusWidget"

    /// Écrit l'instantané partagé puis demande au widget de recharger sa timeline.
    private func publishWidgetSnapshot() {
        guard !DemoMode.isEnabled else { return }
        WidgetSnapshotStore.write(widgetSnapshot)
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: Self.widgetKind)
        #endif
    }

    /// Rafraîchissement léger (véhicule + statut) lancé par iOS en arrière-plan.
    /// N'échoue jamais bruyamment : en cas d'erreur, l'instantané précédent est conservé.
    func refreshStatusForWidget() async {
        NetworkDebugLog.shared.record("BACKGROUND REFRESH started")
        do {
            guard let vehicle = try await client.vehicles().first else { return }
            apply(vehicle)
            apply(try await client.status(vehicleID: vehicle.id))
            publishWidgetSnapshot()
            NetworkDebugLog.shared.record("BACKGROUND REFRESH succeeded")
        } catch {
            if isSessionExpired(error) { clearWidget() }
            NetworkDebugLog.shared.record("BACKGROUND REFRESH failed: \(error.localizedDescription)")
        }
    }

    /// Relit le seul statut du véhicule, pour vérifier l'effet d'une commande.
    func refreshVehicleStatus() async -> ClimateReport {
        guard isAuthenticated, !isLoading, let vehicleID else { return climateReport }
        do {
            let status = try await client.status(vehicleID: vehicleID)
            guard isAuthenticated else { return climateReport } // Déconnexion entre-temps.
            apply(status)
            publishWidgetSnapshot()
        } catch {
            NetworkDebugLog.shared.record("STATUS CHECK failed: \(error.localizedDescription)")
        }
        return climateReport
    }

    private func clearWidget() {
        guard !DemoMode.isEnabled else { return }
        WidgetSnapshotStore.clear()
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadTimelines(ofKind: Self.widgetKind)
        #endif
    }

    func logout() {
        loadTask?.cancel()
        loadTask = nil
        isLoading = false
        if !DemoMode.isEnabled { StellantisAuth.shared.logout() }
        if let vehicleID { TripStore.clear(vehicleID: vehicleID) }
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
        preconditioningPrograms = nil
        serviceBatteryLevel = nil
        chargingLimitPercent = nil
        isLocked = nil
        areDoorsClosed = nil
        isAlarmActive = nil
        isEngineOn = nil
        mileageBeforeMaintenance = nil
        daysBeforeMaintenance = nil
        lastTrip = nil
        recentFuelAverage = nil
        totalFuelConsumedLiters = nil
        instantFuelConsumption = nil
        activeAlertsCount = nil
        latitude = nil
        longitude = nil
        lastReportedAt = nil
        lastSyncAttemptAt = nil
        failedOnNetwork = false
        syncState = .idle
        secondaryWarnings = []
        errorMessage = nil
        clearWidget()
    }
}
