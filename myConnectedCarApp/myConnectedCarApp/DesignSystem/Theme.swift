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

    /// Couleur « unique » de la batterie selon le niveau (0…1) :
    /// rouge (0–10 %), orange (10–25 %), jaune (25–50 %), bleu (50–100 %),
    /// avec transitions dégradées entre les zones.
    static func batteryColor(level: Double) -> Color {
        let level = min(max(level, 0), 1)
        let stops: [(level: Double, rgb: (r: Double, g: Double, b: Double))] = [
            (0.00, (0.96, 0.34, 0.29)),  // rouge
            (0.10, (0.96, 0.34, 0.29)),  // rouge (fin de zone)
            (0.25, (0.98, 0.55, 0.15)),  // orange
            (0.50, (1.00, 0.86, 0.20)),  // jaune
            (0.55, (0.30, 0.70, 1.00)),  // bleu électrique (transition courte jaune → bleu)
            (1.00, (0.30, 0.70, 1.00)),  // bleu électrique
        ]
        for i in 0..<(stops.count - 1) {
            let start = stops[i]
            let end = stops[i + 1]
            if level <= end.level {
                let span = max(end.level - start.level, 0.0001)
                let t = (level - start.level) / span
                return Color(
                    red: start.rgb.r + (end.rgb.r - start.rgb.r) * t,
                    green: start.rgb.g + (end.rgb.g - start.rgb.g) * t,
                    blue: start.rgb.b + (end.rgb.b - start.rgb.b) * t
                )
            }
        }
        return Color(red: 0.30, green: 0.70, blue: 1.00)
    }
}
