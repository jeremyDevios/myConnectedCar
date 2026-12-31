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

    /// Énergie électrique (bleu électrique) — thème noir/orange.
    static let electric = Color(red: 0.30, green: 0.70, blue: 1.0)
    /// Bleu profond pour le bas du liquide de la batterie.
    static let electricDeep = Color(red: 0.10, green: 0.44, blue: 0.98)
    /// Carburant / essence (orange), accent principal du thème.
    static let fuel = Color(red: 1.0, green: 0.55, blue: 0.15)
    /// Orange clair / ambre pour le haut du liquide du réservoir.
    static let fuelLight = Color(red: 1.0, green: 0.76, blue: 0.28)

    /// Fond des cartes et piste des jauges : contraste faible, sans contour.
    static let surface = Color.white.opacity(0.07)
    static let track = Color.white.opacity(0.12)

    /// Séries des graphiques : teintes validées (daltonisme, contraste) sur fond sombre.
    static let chartElectric = Color(red: 0.224, green: 0.529, blue: 0.898)
    static let chartFuel = Color(red: 0.851, green: 0.451, blue: 0.051)

    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.6)

    /// Couleur « unique » de la batterie selon le niveau (0…1).
    static func batteryColor(level: Double) -> Color { BatteryPalette.color(level: level) }
}
