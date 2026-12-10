import Foundation
import Observation

/// État de l'app : authentification + données véhicule exposées aux vues.
@MainActor
@Observable
final class DashboardModel {
    private(set) var isAuthenticated: Bool
    private(set) var isLoading = false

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
    private(set) var lastFetchedAt: Date?

    var errorMessage: String?

    init() {
        isAuthenticated = StellantisAuth.shared.isAuthenticated
    }

    var socProgress: Double {
        guard let soc = stateOfCharge else { return 0 }
        return min(max(soc / 100, 0), 1)
    }

    var socPercent: Int { Int((stateOfCharge ?? 0).rounded()) }
    var isCharging: Bool { chargingStatus == .inProgress }

    func login() async {
        isLoading = true
        defer { isLoading = false }
        do {
            try await StellantisAuth.shared.authenticate()
            isAuthenticated = true
            await load()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func load() async {
        isLoading = true
        defer { isLoading = false }
        do {
            let vehicles = try await StellantisClient.shared.vehicles()
            guard let vehicle = vehicles.first else {
                errorMessage = "Aucun véhicule associé à ce compte."
                return
            }
            vehicleID = vehicle.id
            vehicleName = vehicle.displayName
            brand = vehicle.brand
            model = vehicle.modelName
            vin = vehicle.vin
            pictureURL = vehicle.pictures?.first.flatMap { URL(string: $0) }

            let status = try await StellantisClient.shared.status(vehicleID: vehicle.id)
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

            // Données secondaires, tolérantes aux erreurs.
            if let m = try? await StellantisClient.shared.maintenance(vehicleID: vehicle.id) {
                mileageBeforeMaintenance = m.mileageBeforeMaintenance
                daysBeforeMaintenance = m.daysBeforeMaintenance
            }
            if let t = try? await StellantisClient.shared.lastTrip(vehicleID: vehicle.id) {
                lastTripDistance = t.distance
                lastTripDuration = t.duration
                lastTripAvgSpeed = t.kinetic?.avgSpeed.map { $0 * 3.6 }
                lastTripConsumption = t.energyConsumptions?.first(where: { $0.type == "Electric" })?.avgConsumption
                lastTripFuelConsumption = t.energyConsumptions?.first(where: { $0.type == "Fuel" })?.avgConsumption
            }
            if let a = try? await StellantisClient.shared.alerts(vehicleID: vehicle.id) {
                activeAlertsCount = a.filter { $0.active == true }.count
            }
            if let c = try? await StellantisClient.shared.customerID() {
                customerID = c
            }

            lastFetchedAt = Date()
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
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
        lastFetchedAt = nil
        errorMessage = nil
    }
}
