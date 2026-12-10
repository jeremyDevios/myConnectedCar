import SwiftUI

/// Palette et tokens du design (référence Tesla / sobre / sombre).
enum Theme {
    /// Fond quasi noir, légèrement froid.
    static let background = Color(red: 0.035, green: 0.04, blue: 0.055)

    static let batteryGreen = Color(red: 0.28, green: 0.86, blue: 0.55)
    static let batteryAmber = Color(red: 0.95, green: 0.74, blue: 0.24)
    static let batteryOrange = Color(red: 0.98, green: 0.55, blue: 0.15)
    static let batteryYellow = Color(red: 1.0, green: 0.86, blue: 0.2)
    static let batteryRed = Color(red: 0.96, green: 0.34, blue: 0.29)
    static let heat = Color(red: 1.0, green: 0.55, blue: 0.2)
    static let cool = Color(red: 0.35, green: 0.68, blue: 1.0)

    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.6)

    /// Couleur de la batterie selon le niveau (0…1).
    static func batteryColor(level: Double) -> Color {
        switch level {
        case ..<0.20: return batteryRed
        case ..<0.50: return batteryAmber
        default: return batteryGreen
        }
    }
}
