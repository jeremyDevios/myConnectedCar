import Foundation

/// Mode démo : aucune requête réseau, aucun jeton, aucune commande réelle.
/// S'active avec l'argument de lancement `-demo <scénario>`, en Debug uniquement.
enum DemoMode {
    enum Scenario: String {
        case parked, charging, empty, warnings, offline, denied, slow
    }

    static let scenario: Scenario? = {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "demo").flatMap(Scenario.init(rawValue:))
        #else
        return nil
        #endif
    }()

    static var isEnabled: Bool { scenario != nil }

    /// Intervalle de synchronisation raccourci pour les tests (`-syncInterval 20`).
    static var syncInterval: TimeInterval? {
        guard isEnabled else { return nil }
        let value = UserDefaults.standard.double(forKey: "syncInterval")
        return value > 0 ? value : nil
    }
}

#if DEBUG
/// Valeurs fictives : ne jamais y recopier les chiffres d'un vrai véhicule (elles servent
/// aux captures publiées).
/// Réponses JSON au format de l'API, décodées par les mêmes modèles que la production.
@MainActor
final class DemoClient: APIClient {
    private var scenario: DemoMode.Scenario { DemoMode.scenario ?? .parked }

    private func respond<T: Decodable>(_ json: String) async throws -> T {
        try await Task.sleep(for: scenario == .slow ? .seconds(6) : .milliseconds(500))
        if scenario == .offline { throw URLError(.notConnectedToInternet) }
        if scenario == .denied { throw APIError.http(401, "Unauthorized") }
        return try JSONDecoder().decode(T.self, from: Data(json.utf8))
    }

    private func date(hoursAgo: Double) -> String {
        ISO8601DateFormatter().string(from: Date().addingTimeInterval(-hoursAgo * 3600))
    }

    func vehicles() async throws -> [Vehicle] {
        let list: VehicleList = try await respond("""
        {"_embedded":{"vehicles":[{"id":"demo","vin":"VR7DEMO0000000000","brand":"Citroën",
        "label":"C5 Aircross","motorization":"Hybrid","pictures":[]}]}}
        """)
        return list.embedded.vehicles
    }

    func status(vehicleID: String) async throws -> VehicleStatus {
        let isCharging = scenario == .charging
        let charging = isCharging
            ? #"{"status":"InProgress","plugged":true,"chargingMode":"Slow","chargingRate":18,"remainingTime":"PT1H25M","type":"Partial"}"#
            : #"{"status":"Disconnected","plugged":false,"chargingMode":"No","chargingRate":0,"remainingTime":"PT0S","type":"Partial"}"#
        // Batterie vide : reproduit le défaut du serveur (« 100 % » avec 0 km).
        let battery = scenario == .empty ? #""level":100,"autonomy":0"# : #""level":72,"autonomy":38"#
        // `Finished` : valeur absente de nos énumérations, elle ne doit pas casser le décodage.
        return try await respond("""
        {"updatedAt":"\(date(hoursAgo: isCharging ? 0.1 : 26))",
         "battery":{"voltage":82},"environment":{"air":{"temp":8}},
         "energies":[
          {"type":"Electric",\(battery),"extension":{"electric":{
            "battery":{"health":{"capacity":94,"resistance":96}},"charging":\(charging)}}},
          {"type":"Fuel","level":64,"autonomy":420,"extension":{"fuel":{"consumptions":{"total":150000}}}}],
         "preconditioning":{"airConditioning":{"status":"Finished"}},
         "odometer":{"mileage":42000},"ignition":{"type":"Stop"},
         "doorsState":{"lockedStates":["Locked"],"opening":[{"identifier":"Driver","state":"Closed"}]},
         "alarm":{"status":{"activation":"Inactive"}},
         "lastPosition":{"geometry":{"type":"Point","coordinates":[2.2945,48.8584]}}}
        """)
    }

    func maintenance(vehicleID: String) async throws -> VehicleMaintenance {
        try await respond(#"{"mileageBeforeMaintenance":12000,"daysBeforeMaintenance":180}"#)
    }

    func trips(vehicleID: String, since: String?) async throws -> [Trip] {
        if scenario == .warnings { throw APIError.http(503, "Service Unavailable") }
        let after = since.flatMap(ISO8601DateParser.parse)
        let items = demoTrips().filter { after == nil || $0.date >= (after ?? .distantPast) }.map(\.json)
        let page: Trips = try await respond("{\"_embedded\":{\"trips\":[\(items.joined(separator: ","))]}}")
        return page.embedded.trips
    }

    /// Environ 14 mois de trajets, pseudo-aléatoires mais identiques d'un lancement à l'autre.
    private func demoTrips() -> [(date: Date, json: String)] {
        var seed: UInt64 = 42
        func random() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1
            return Double(seed >> 33) / Double(UInt32.max >> 1)
        }
        func item(id: Int, hours: Double, km: Double, minutes: Double, fuel: Double, electric: Double)
            -> (date: Date, json: String) {
            let date = Date().addingTimeInterval(-hours * 3600)
            let json = """
            {"id":"demo-\(id)","distance":\(km),"duration":\(minutes * 60),
             "startedAt":"\(ISO8601DateFormatter().string(from: date))","zeroEmissionRatio":\(electric),
             "energyConsumptions":[{"type":"Fuel","avgConsumption":\((fuel * (100 - electric) / 100).rounded())},{"type":"Electric","avgConsumption":\((electric * 210).rounded())}]}
            """
            return (date, json)
        }
        var trips = [item(id: 0, hours: 3, km: 12.4, minutes: 21, fuel: 720, electric: 62)]
        var hours = 27.0
        var id = 1
        while hours < 420 * 24 {
            let isLong = random() > 0.93
            let km = ((isLong ? 60 + random() * 240 : 2 + random() * 28) * 10).rounded() / 10
            let electric = (isLong ? 4 + random() * 14 : 20 + random() * 80).rounded()
            let fuel = (isLong ? 580 + random() * 120 : 640 + random() * 220).rounded()
            trips.append(item(id: id, hours: hours, km: km, minutes: (km * (isLong ? 0.7 : 1.7)).rounded(),
                              fuel: fuel, electric: electric))
            hours += 7 + random() * 36
            id += 1
        }
        return trips
    }

    func alerts(vehicleID: String) async throws -> [VehicleAlert] {
        try await Task.sleep(for: .milliseconds(200))
        // Même réponse que l'API réelle quand aucune alerte n'existe.
        return try StellantisClient.emptyIfNotFound { throw APIError.http(404, "No alert was found.") }
    }

    func customerID() async throws -> String { "DEMO" }
}
#endif
