import Foundation

/// Totaux et moyennes d'un ensemble de trajets. Calculs purs, sans interface.
struct TripStats {
    var tripCount = 0
    var distance = 0.0                // km
    var duration: TimeInterval = 0    // s
    var fuelLiters = 0.0
    var electricKWh = 0.0

    private var timedDistance = 0.0
    private var fuelDistance = 0.0
    private var kwhDistance = 0.0
    private var ratioDistance = 0.0
    private var zeroEmissionDistance = 0.0

    init(_ trips: [Trip] = []) {
        for trip in trips {
            tripCount += 1
            let km = trip.distance ?? 0
            distance += km
            duration += trip.duration ?? 0
            if (trip.duration ?? 0) > 0 { timedDistance += km }
            if let per100 = trip.fuelPer100 {
                fuelLiters += per100 * km / 100
                fuelDistance += km
            }
            if let per100 = trip.kwhPer100 {
                electricKWh += per100 * km / 100
                kwhDistance += km
            }
            if let share = trip.electricShare {
                ratioDistance += km
                zeroEmissionDistance += share * km
            }
        }
    }

    var fuelPer100: Double? { fuelDistance > 0 ? fuelLiters / fuelDistance * 100 : nil }
    var kwhPer100: Double? { kwhDistance > 0 ? electricKWh / kwhDistance * 100 : nil }
    var averageSpeed: Double? { duration > 0 && timedDistance > 0 ? timedDistance / (duration / 3600) : nil }

    /// Vrai quand la répartition électrique / essence couvre tous les kilomètres.
    var hasElectricSplit: Bool { distance > 0 && ratioDistance >= distance * 0.99 }
    var electricDistance: Double { zeroEmissionDistance }
    var thermalDistance: Double { max(distance - zeroEmissionDistance, 0) }
    var electricShare: Double? { ratioDistance > 0 ? zeroEmissionDistance / ratioDistance : nil }
}

extension Trip {
    /// L/100 km (valeur brute ×100).
    var fuelPer100: Double? {
        energyConsumptions?.first { $0.type == "Fuel" }?.avgConsumption.map { $0 / 100 }
    }
    /// kWh/100 km (valeur brute ×1000).
    var kwhPer100: Double? {
        energyConsumptions?.first { $0.type == "Electric" }?.avgConsumption.map { $0 / 1000 }
    }
    /// Part du trajet roulée sans émission (0…1). L'API l'exprime de 0 à 100.
    var electricShare: Double? {
        zeroEmissionRatio.map { min(max($0 / 100, 0), 1) }
    }
    var endedDate: Date? {
        ISO8601DateParser.parse(stoppedAt)
            ?? duration.flatMap { seconds in startedDate?.addingTimeInterval(seconds) }
    }
}

/// Pas de temps des graphiques ; chaque fenêtre affiche un nombre fixe de colonnes.
enum TripGranularity: String, CaseIterable, Identifiable {
    case day, week, month

    var id: String { rawValue }
    var title: String {
        switch self {
        case .day: return String(localized: "Jour")
        case .week: return String(localized: "Semaine")
        case .month: return String(localized: "Mois")
        }
    }
    var component: Calendar.Component {
        switch self {
        case .day: return .day
        case .week: return .weekOfYear
        case .month: return .month
        }
    }
    var bucketCount: Int {
        switch self {
        case .day: return 14
        case .week: return 12
        case .month: return 12
        }
    }
}

struct TripBucket: Identifiable {
    let start: Date
    let end: Date
    let trips: [Trip]
    let stats: TripStats
    var id: Date { start }
}

/// Fenêtre de `bucketCount` colonnes ; `offset` 0 = fenêtre courante, 1 = la précédente, etc.
struct TripWindow {
    let buckets: [TripBucket]
    let stats: TripStats
    var trips: [Trip] { buckets.flatMap(\.trips) }

    init(trips: [(date: Date, trip: Trip)], granularity: TripGranularity, offset: Int,
         now: Date = Date(), calendar: Calendar = .current) {
        let unit = granularity.component
        let currentStart = calendar.dateInterval(of: unit, for: now)?.start ?? now
        let count = granularity.bucketCount
        var buckets: [TripBucket] = []
        for index in 0..<count {
            let back = offset * count + (count - 1 - index)
            guard let start = calendar.date(byAdding: unit, value: -back, to: currentStart),
                  let end = calendar.date(byAdding: unit, value: 1, to: start) else { continue }
            let inside = trips.filter { $0.date >= start && $0.date < end }.map(\.trip)
            buckets.append(TripBucket(start: start, end: end, trips: inside, stats: TripStats(inside)))
        }
        self.buckets = buckets
        self.stats = TripStats(buckets.flatMap(\.trips))
    }
}
