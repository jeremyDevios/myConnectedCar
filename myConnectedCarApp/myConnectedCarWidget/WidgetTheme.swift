import SwiftUI

/// Palette du widget (copie autonome de `Theme` — target séparé).
enum WidgetTheme {
    static let background = Color(red: 0.035, green: 0.04, blue: 0.055)
    static let electric = Color(red: 0.30, green: 0.70, blue: 1.0)
    static let fuel = Color(red: 1.0, green: 0.55, blue: 0.15)
    static let fuelLight = Color(red: 1.0, green: 0.76, blue: 0.28)
    static let textPrimary = Color.white
    static let textSecondary = Color.white.opacity(0.6)

    static func batteryColor(level: Double) -> Color { BatteryPalette.color(level: level) }
}
