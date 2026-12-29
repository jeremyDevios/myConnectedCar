import Foundation

/// Parse une date ISO8601 renvoyée par l'API Stellantis (avec ou sans fraction de seconde).
enum ISO8601DateParser {
    // Créer un formateur coûte cher : ils sont partagés, car appelés à chaque tri de trajets.
    private static let fractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
    private static let whole = ISO8601DateFormatter()

    static func parse(_ string: String?) -> Date? {
        guard let string, !string.isEmpty else { return nil }
        return fractional.date(from: string) ?? whole.date(from: string)
    }
}
