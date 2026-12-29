import Foundation

/// Prix saisis par l'utilisateur et consommation de référence pour estimer l'économie.
struct EnergyPrices: Equatable {
    var fuel: Double         // €/L
    var electricity: Double  // €/kWh (0 possible : recharge gratuite)
    /// L/100 km qu'auraient coûtés les kilomètres roulés en électrique.
    var referenceFuelPer100: Double

    /// `-1` signifie « non saisi ».
    init?(fuel: Double, electricity: Double, reference: Double, history: TripStats) {
        guard fuel > 0, electricity >= 0 else { return nil }
        self.fuel = fuel
        self.electricity = electricity
        referenceFuelPer100 = reference > 0 ? reference : Self.estimatedReference(history)
    }

    static let fallbackReference = 7.0

    /// Litres rapportés aux seuls kilomètres thermiques. Valeur par défaut si l'historique
    /// est trop court ou donne un résultat invraisemblable.
    static func estimatedReference(_ history: TripStats) -> Double {
        guard history.hasElectricSplit, history.thermalDistance >= 100 else { return fallbackReference }
        let value = history.fuelLiters / history.thermalDistance * 100
        return (4...12).contains(value) ? value : fallbackReference
    }
}

struct EnergyCost {
    let fuel: Double
    let electricity: Double
    /// Essence évitée moins électricité payée ; `nil` si les données électriques manquent.
    let savings: Double?
    var total: Double { fuel + electricity }

    init(_ stats: TripStats, prices: EnergyPrices) {
        fuel = stats.fuelLiters * prices.fuel
        electricity = stats.electricKWh * prices.electricity
        if stats.electricDistance > 0, stats.electricKWh > 0 {
            savings = stats.electricDistance * prices.referenceFuelPer100 / 100 * prices.fuel - electricity
        } else {
            savings = nil
        }
    }
}

/// Un mois face au même mois de l'année précédente. Pour le mois en cours, les deux
/// s'arrêtent au même jour, afin de comparer des durées égales.
struct YearComparison {
    let month: Date
    let previousMonth: Date
    let current: TripStats
    let previous: TripStats
    /// Dernier jour comparé quand le mois n'est pas terminé.
    let throughDay: Int?
    /// L'historique commence après le début du mois de référence.
    let isPreviousIncomplete: Bool

    init(trips: [(date: Date, trip: Trip)], month: Date, now: Date = Date(), calendar: Calendar = .current) {
        let start = calendar.dateInterval(of: .month, for: month)?.start ?? month
        let previousStart = calendar.date(byAdding: .year, value: -1, to: start) ?? start
        let isRunning = calendar.isDate(start, equalTo: now, toGranularity: .month)
        let day = calendar.component(.day, from: now)

        func stats(from: Date) -> TripStats {
            var end = calendar.date(byAdding: .month, value: 1, to: from) ?? from
            if isRunning, let cut = calendar.date(byAdding: .day, value: day, to: from) {
                end = min(end, cut)
            }
            return TripStats(trips.filter { $0.date >= from && $0.date < end }.map(\.trip))
        }

        self.month = start
        previousMonth = previousStart
        current = stats(from: start)
        previous = stats(from: previousStart)
        throughDay = isRunning ? day : nil
        isPreviousIncomplete = trips.map(\.date).min().map {
            $0 > (calendar.date(byAdding: .day, value: 1, to: previousStart) ?? previousStart)
        } ?? true
    }
}
