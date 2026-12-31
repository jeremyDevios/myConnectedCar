import Foundation

/// Formatage centralisé des valeurs (aucune unité en dur éparpillée dans les vues).
enum Formatting {
    static func percent(_ value: Double?) -> String {
        guard let value else { return "—" }
        return "\(Int(value.rounded()))"
    }

    static func kilometers(_ value: Double?) -> String {
        guard let value else { return "—" }
        return Int(value.rounded()).formatted()
    }

    static func temperature(_ value: Double?) -> String {
        guard let value else { return "—" }
        return "\(Int(value.rounded()))°"
    }

    static func kwh(_ value: Double?) -> String {
        guard let value else { return "—" }
        return value.formatted(.number.precision(.fractionLength(1)))
    }

    /// Consommation électrique brute (Wh/100 km) → kWh/100 km.
    static func electricConsumption(_ raw: Double?) -> String {
        guard let raw else { return "—" }
        return (raw / 1000).formatted(.number.precision(.fractionLength(1)))
    }

    /// Consommation de carburant brute (trajets) → L/100 km.
    static func fuelConsumption(_ raw: Double?) -> String {
        guard let raw else { return "—" }
        return (raw / 100).formatted(.number.precision(.fractionLength(1)))
    }

    /// Montant en euros ; les centimes seulement sous 100 €.
    static func euros(_ value: Double) -> String {
        value.formatted(.currency(code: "EUR").precision(.fractionLength(abs(value) < 100 ? 2 : 0)))
    }

    /// Volume en litres (entier, groupé).
    static func liters(_ value: Double?) -> String {
        guard let value else { return "—" }
        return value.formatted(.number.grouping(.automatic).precision(.fractionLength(0)))
    }

    static func oneDecimal(_ value: Double?) -> String {
        guard let value else { return "—" }
        return value.formatted(.number.precision(.fractionLength(1)))
    }

    /// Vitesse en km/h (entier).
    static func speed(_ value: Double?) -> String {
        guard let value else { return "—" }
        return value.formatted(.number.precision(.fractionLength(0)))
    }

    static func mileage(_ value: Double?) -> String {
        guard let value else { return "—" }
        return value.formatted(.number.grouping(.automatic).precision(.fractionLength(0)))
    }

    /// Durée restante (ex. "3 h 15 min" ou "42 min").
    static func duration(_ seconds: TimeInterval?) -> String {
        guard let seconds, seconds > 0 else { return "—" }
        let hours = Int(seconds) / 3600
        let minutes = (Int(seconds) % 3600) / 60
        // Au-delà de 100 h les minutes n'apportent rien et débordent des cellules.
        if hours >= 100 { return "\(hours) h" }
        if hours > 0, minutes == 0 { return "\(hours) h" }
        if hours > 0 { return "\(hours) h \(minutes) min" }
        return "\(minutes) min"
    }

    static func relativeTime(_ date: Date?) -> String {
        guard let date else { return "—" }
        // Garde-fou : une horloge légèrement en avance ne doit pas afficher de valeur négative.
        let seconds = max(0, Int(Date().timeIntervalSince(date)))
        if seconds < 60 { return String(localized: "à l'instant") }
        let minutes = seconds / 60
        if minutes < 60 { return String(localized: "il y a \(minutes) min") }
        let hours = minutes / 60
        if hours < 24 { return String(localized: "il y a \(hours) h") }
        return String(localized: "il y a \(hours / 24) j")
    }
}
