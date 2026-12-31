import Foundation

/// Réponse de `GET /user/vehicles/{id}/status`.
/// Les clés JSON sont en camelCase ; seules `_embedded` et `extension` (mot-clé Swift)
/// nécessitent un CodingKey.
struct VehicleStatus: Decodable {
    let battery: ServiceBattery?
    let environment: Environment?
    let energies: [Energy]?
    let preconditioning: Preconditioning?
    let odometer: Odometer?
    let kinetic: Kinetic?
    let ignition: Ignition?
    let doorsState: DoorsState?
    let alarm: Alarm?
    let lastPosition: VehiclePosition?
    let updatedAt: String?

    // MARK: - Accès métier pratiques

    var electric: Energy? { energies?.first { $0.type == .electric } }
    var fuel: Energy? { energies?.first { $0.type == .fuel } }

    /// Date à laquelle le statut a réellement été remonté par le véhicule
    /// (champ `updatedAt` global, sinon celui des énergies électrique / carburant).
    var reportedAt: Date? {
        if let top = updatedAt, let date = ISO8601DateParser.parse(top) { return date }
        if let e = electric?.updatedAt, let date = ISO8601DateParser.parse(e) { return date }
        if let f = fuel?.updatedAt, let date = ISO8601DateParser.parse(f) { return date }
        return nil
    }

    /// Niveau de batterie / état de charge, en %.
    ///
    /// Batterie vide, le serveur Stellantis envoie parfois « 100 % » avec 0 km d'autonomie
    /// (défaut connu, corrigé de la même façon par l'intégration Home Assistant de référence).
    /// Les deux valeurs viennent de la même réponse : sans autonomie, le niveau reste tel quel.
    /// Une charge terminée est exclue : là, c'est l'autonomie qui n'est pas encore à jour.
    var stateOfCharge: Double? {
        guard let level = electric?.level else { return nil }
        if level > 90, electric?.autonomy == 0, charging?.status != .finished { return 0 }
        return level
    }
    /// Autonomie électrique, en km.
    var electricRangeKm: Double? { electric?.autonomy }
    /// Énergie résiduelle, en kWh (véhicules 100 % électriques surtout).
    var residualKWh: Double? { electric?.residual }
    /// Niveau de carburant, en % (PHEV / thermique).
    var fuelLevel: Double? { fuel?.level }
    /// Autonomie thermique, en km.
    var fuelRangeKm: Double? { fuel?.autonomy }
    /// Carburant total consommé (litres, cumul à vie).
    /// L'API renvoie la valeur en centilitres (×100) → conversion en litres.
    var totalFuelConsumedLiters: Double? {
        guard let total = fuel?.ext?.fuel?.consumptions?.total else { return nil }
        return total / 100
    }
    /// Consommation instantanée de carburant (L/100 km).
    var instantFuelConsumption: Double? { fuel?.ext?.fuel?.consumptions?.instant }
    /// Autonomie totale (électrique + thermique), en km.
    var totalAutonomyKm: Double? {
        guard let e = electricRangeKm, let f = fuelRangeKm else { return electricRangeKm ?? fuelRangeKm }
        return e + f
    }
    /// Niveau de la batterie de servitude (12 V), en %.
    /// Malgré son nom, le champ `voltage` de l'API contient un pourcentage
    /// (même interprétation que l'intégration Home Assistant de référence).
    var serviceBatteryLevel: Double? { battery?.voltage }
    var charging: ElectricCharging? { electric?.ext?.electric?.charging }
    var batteryHealth: BatteryHealth? { electric?.ext?.electric?.battery?.health }
    var batteryLoad: BatteryLoad? { electric?.ext?.electric?.battery?.load }
    /// Température extérieure / habitacle, en °C.
    var outsideTemperature: Double? { environment?.air?.temp }
    var mileageKm: Double? { odometer?.mileage }
    var isMoving: Bool? { kinetic?.moving }
    var isPreconditioningActive: Bool? {
        guard let status = preconditioning?.airConditioning?.status else { return nil }
        return status == .enabled || status == .inProgress
    }

    /// Véhicule verrouillé ? Valeurs de l'API : « Locked », « SuperLocked », « Unlocked »
    /// et des variantes partielles (« DriverDoorUnlocked », « RearDoorsLocked »…).
    var isLocked: Bool? {
        guard let states = doorsState?.lockedStates, !states.isEmpty else { return nil }
        if states.contains(where: { $0.hasSuffix("Unlocked") }) { return false }
        if states.contains("Locked") || states.contains("SuperLocked") { return true }
        return nil // Un verrouillage partiel seul ne dit rien du reste du véhicule.
    }

    /// Programmes de préchauffage enregistrés sur le véhicule ; `nil` s'ils ne sont pas remontés.
    var preconditioningPrograms: [PreconditioningProgram]? { preconditioning?.airConditioning?.programs }

    /// Toutes les portes/coffre fermés ?
    var areDoorsClosed: Bool? {
        guard let openings = doorsState?.opening, !openings.isEmpty else { return nil }
        return !openings.contains { $0.state == "Open" }
    }

    /// Coordonnée GPS (GeoJSON : `coordinates` = [longitude, latitude]).
    var coordinate: (latitude: Double, longitude: Double)? {
        guard let coords = lastPosition?.geometry?.coordinates, coords.count >= 2 else { return nil }
        return (coords[1], coords[0])
    }

    /// Limite de charge en % (80 si « Partial », sinon 100).
    var chargingLimitPercent: Int? {
        guard let type = charging?.type, !type.isEmpty else { return nil }
        return type == "Partial" ? 80 : 100
    }

    /// Alarme activée ?
    var isAlarmActive: Bool? {
        guard let activation = alarm?.status?.activation, !activation.isEmpty else { return nil }
        return activation == "Active"
    }

    /// Moteur thermique en marche ?
    var isEngineOn: Bool? {
        guard let type = ignition?.type, !type.isEmpty else { return nil }
        return type == "StartUp"
    }
}

// MARK: - Sous-structures

struct ServiceBattery: Decodable {
    let current: Double?
    let voltage: Double?
}

struct Environment: Decodable {
    let air: Air?
    let luminosity: Luminosity?
}

struct Air: Decodable {
    let temp: Double?
}

struct Luminosity: Decodable {
    let day: Bool?
}

struct Odometer: Decodable {
    let mileage: Double?
}

struct Kinetic: Decodable {
    let moving: Bool?
    let speed: Double?
}

struct Ignition: Decodable {
    let type: String?
}

struct Energy: Decodable {
    let type: EnergyType
    let level: Double?
    let autonomy: Double?
    let residual: Double?
    let updatedAt: String?
    let ext: Extension?

    enum CodingKeys: String, CodingKey {
        case type, level, autonomy, residual, updatedAt
        case ext = "extension"
    }
}

enum EnergyType: String, Decodable {
    case electric = "Electric"
    case fuel = "Fuel"
    case unknown

    init(from decoder: Decoder) throws {
        self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
    }
}

struct Extension: Decodable {
    let electric: ElectricExtension?
    let fuel: FuelExtension?
}

struct ElectricExtension: Decodable {
    let battery: ElectricBattery?
    let charging: ElectricCharging?
}

struct ElectricBattery: Decodable {
    let health: BatteryHealth?
    let load: BatteryLoad?
}

/// État de santé (SoH) : capacité restante (%) et résistance interne (%).
struct BatteryHealth: Decodable {
    let capacity: Double?
    let resistance: Double?
}

/// Capacité / résiduel de la batterie de traction, en kWh.
struct BatteryLoad: Decodable {
    let capacity: Double?
    let residual: Double?
}

struct ElectricCharging: Decodable {
    let status: ChargingStatus?
    let plugged: Bool?
    /// "No", "Slow", "Quick".
    let chargingMode: String?
    /// Vitesse de charge en km/h gagnés.
    let chargingRate: Int?
    /// Durée restante au format ISO8601 (ex. "PT3H15M").
    let remainingTime: String?
    let nextDelayedTime: String?
    /// "Partial" si limite de charge à 80 % activée, sinon "Full"/"No".
    let type: String?

    /// `remainingTime` ("PT#H#M#S") converti en secondes.
    var remainingSeconds: TimeInterval? {
        guard let remainingTime else { return nil }
        return ISO8601DurationParser.seconds(from: remainingTime)
    }
}

enum ChargingStatus: String, Decodable {
    case inProgress = "InProgress"
    case finished = "Finished"
    case stopped = "Stopped"
    case disconnected = "Disconnected"
    case failure = "Failure"
    /// Valeur non documentée : elle ne doit pas faire échouer le décodage de tout le statut.
    case unknown

    init(from decoder: Decoder) throws {
        self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
    }
}

struct FuelExtension: Decodable {
    let consumptions: FuelConsumptions?
}

struct FuelConsumptions: Decodable {
    let total: Double?
    let instant: Double?
}

struct Preconditioning: Decodable {
    let airConditioning: AirConditioning?
}

struct AirConditioning: Decodable {
    let status: PreconditioningStatus?
    let programs: [PreconditioningProgram]?
}

enum PreconditioningStatus: String, Decodable {
    case enabled = "Enabled"
    case disabled = "Disabled"
    case inProgress = "InProgress"
    case unknown

    init(from decoder: Decoder) throws {
        self = Self(rawValue: try decoder.singleValueContainer().decode(String.self)) ?? .unknown
    }
}

struct DoorsState: Decodable {
    let lockedStates: [String]?
    let opening: [DoorOpening]?
}

struct DoorOpening: Decodable {
    let identifier: String?
    let state: String?
}

struct Alarm: Decodable {
    let status: AlarmStatus?
}

struct AlarmStatus: Decodable {
    let activation: String?
}

struct VehiclePosition: Decodable {
    let geometry: PositionGeometry?
    let properties: PositionProperties?
}

struct PositionGeometry: Decodable {
    let coordinates: [Double]?
    let type: String?
}

struct PositionProperties: Decodable {
    let updatedAt: String?
}
