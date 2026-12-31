import Foundation

/// Programme de préchauffage tel que remonté par le véhicule. Deux formes sont acceptées :
/// celle de l'API REST (`occurence`, `start`, `slot`, `enabled`) et celle des commandes
/// MQTT (`day`, `hour`, `minute`, `on`). Aucun champ ne doit faire échouer le décodage
/// du statut : une forme inconnue est signalée au moment d'envoyer une commande.
struct PreconditioningProgram: Decodable, Equatable {
    var occurrenceDays: [String]? = nil
    var start: String? = nil
    var slot: Int? = nil
    var enabled: Bool? = nil
    var day: [Int]? = nil
    var hour: Int? = nil
    var minute: Int? = nil
    var on: Int? = nil
    /// Noms des champs reçus, pour diagnostiquer un format inconnu (jamais les valeurs).
    var receivedKeys: [String] = []

    private enum CodingKeys: String, CodingKey {
        case occurence, start, slot, enabled, day, hour, minute, on
    }

    private struct Occurrence: Decodable { let day: [String]? }

    private struct AnyKey: CodingKey {
        let stringValue: String
        var intValue: Int? { nil }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }

    init() {}

    init(from decoder: Decoder) throws {
        receivedKeys = (try? decoder.container(keyedBy: AnyKey.self))?.allKeys.map(\.stringValue).sorted() ?? []
        guard let values = try? decoder.container(keyedBy: CodingKeys.self) else { return }
        occurrenceDays = (try? values.decode(Occurrence.self, forKey: .occurence))?.day
        start = try? values.decode(String.self, forKey: .start)
        slot = try? values.decode(Int.self, forKey: .slot)
        enabled = try? values.decode(Bool.self, forKey: .enabled)
        day = try? values.decode([Int].self, forKey: .day)
        hour = try? values.decode(Int.self, forKey: .hour)
        minute = try? values.decode(Int.self, forKey: .minute)
        on = try? values.decode(Int.self, forKey: .on)
    }
}

/// Programme au format attendu par la commande `/ThermalPrecond`.
struct ThermalProgram: Equatable {
    var day: [Int]
    var hour: Int
    var minute: Int
    var on: Int

    /// Emplacement vide, valeurs de l'application officielle.
    static let empty = ThermalProgram(day: [0, 0, 0, 0, 0, 0, 0], hour: 34, minute: 7, on: 0)

    var payload: [String: Any] { ["day": day, "hour": hour, "minute": minute, "on": on] }
}

enum ThermalProgramError: LocalizedError {
    case unrecognized

    var errorDescription: String? {
        String(localized: "Commande non envoyée : vos programmations de préchauffage sont dans un format inconnu et auraient été effacées.")
    }
}

/// La commande de préchauffage remplace toujours les quatre programmes du véhicule :
/// il faut donc lui renvoyer ceux qu'il a déjà.
enum ThermalPrograms {
    private static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    /// - Parameter programs: programmes du dernier statut ; `nil` s'ils n'ont pas été remontés.
    static func command(from programs: [PreconditioningProgram]?) throws -> [String: ThermalProgram] {
        var result: [String: ThermalProgram] = [:]
        var usedSlots: Set<Int> = []
        for (index, program) in (programs ?? []).enumerated() {
            let slot = program.slot ?? index + 1
            guard (1...4).contains(slot), usedSlots.insert(slot).inserted else {
                throw ThermalProgramError.unrecognized
            }
            result["program\(slot)"] = try convert(program)
        }
        for slot in 1...4 where result["program\(slot)"] == nil {
            result["program\(slot)"] = .empty
        }
        return result
    }

    private static func convert(_ program: PreconditioningProgram) throws -> ThermalProgram {
        if let day = program.day, day.count == 7,
           let hour = program.hour, let minute = program.minute, let on = program.on {
            return ThermalProgram(day: day, hour: hour, minute: minute, on: on)
        }
        if let enabled = program.enabled {
            if let start = program.start, let seconds = ISO8601DurationParser.seconds(from: start) {
                let names = program.occurrenceDays ?? []
                guard names.allSatisfy(weekdays.contains) else { throw ThermalProgramError.unrecognized }
                return ThermalProgram(day: weekdays.map { names.contains($0) ? 1 : 0 },
                                      hour: Int(seconds) / 3600,
                                      minute: (Int(seconds) % 3600) / 60,
                                      on: enabled ? 1 : 0)
            }
            if !enabled, program.start == nil { return .empty }
        }
        throw ThermalProgramError.unrecognized
    }
}
