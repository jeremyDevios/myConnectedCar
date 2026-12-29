import SwiftUI

/// Palette du widget (copie autonome de `Theme` — target séparé).
enum WidgetTheme {
    static let background = Color(red: 0.035, green: 0.04, blue: 0.055)
    static let electric = Color(red: 0.30, green: 0.70, blue: 1.0)
    static let fuel = Color(red: 1.0, green: 0.55, blue: 0.15)
    static let fuelLight = Color(red: 1.0, green: 0.76, blue: 0.28)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.6)

    static func batteryColor(level: Double) -> Color {
        let level = min(max(level, 0), 1)
        let stops: [(level: Double, rgb: (Double, Double, Double))] = [
            (0.00, (0.96, 0.34, 0.29)),  // rouge
            (0.10, (0.96, 0.34, 0.29)),
            (0.25, (0.98, 0.55, 0.15)),  // orange
            (0.50, (1.00, 0.86, 0.20)),  // jaune
            (0.55, (0.30, 0.70, 1.00)),  // bleu électrique
            (1.00, (0.30, 0.70, 1.00)),
        ]
        for i in 0..<(stops.count - 1) {
            let start = stops[i]
            let end = stops[i + 1]
            if level <= end.level {
                let span = max(end.level - start.level, 0.0001)
                let t = (level - start.level) / span
                return Color(
                    red: start.rgb.0 + (end.rgb.0 - start.rgb.0) * t,
                    green: start.rgb.1 + (end.rgb.1 - start.rgb.1) * t,
                    blue: start.rgb.2 + (end.rgb.2 - start.rgb.2) * t
                )
            }
        }
        return Color(red: 0.30, green: 0.70, blue: 1.00)
    }
}
