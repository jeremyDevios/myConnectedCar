import Foundation

/// Cache local des trajets (fichier JSON dans Documents), pour ne pas
/// re-télécharger tout l'historique à chaque ouverture.
enum TripStore {
    private static func cacheURL(vehicleID: String) -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("trips-\(vehicleID).json")
    }

    static func load(vehicleID: String) -> [Trip] {
        guard let data = try? Data(contentsOf: cacheURL(vehicleID: vehicleID)) else { return [] }
        return (try? JSONDecoder().decode([Trip].self, from: data)) ?? []
    }

    static func save(_ trips: [Trip], vehicleID: String) {
        guard let data = try? JSONEncoder().encode(trips) else { return }
        try? data.write(to: cacheURL(vehicleID: vehicleID), options: [.atomic, .completeFileProtection])
    }

    /// Supprime l'historique local (déconnexion).
    static func clear(vehicleID: String) {
        try? FileManager.default.removeItem(at: cacheURL(vehicleID: vehicleID))
    }
}
