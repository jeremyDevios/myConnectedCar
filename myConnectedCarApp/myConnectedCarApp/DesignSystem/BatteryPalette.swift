import SwiftUI

/// Couleur de la batterie selon son niveau. Compilé dans l'app et dans le widget.
enum BatteryPalette {
    /// En dessous, la batterie est entièrement rouge.
    static let lowLevel = 0.15
    /// Au-dessus, elle est entièrement bleue.
    static let highLevel = 0.60

    typealias RGB = (red: Double, green: Double, blue: Double)

    /// Dégradé continu entre les deux seuils. Le passage par le vert évite le gris
    /// que donnerait un mélange direct du jaune et du bleu.
    private static let stops: [(level: Double, rgb: RGB)] = [
        (lowLevel, (0.96, 0.34, 0.29)),   // rouge
        (0.27, (0.98, 0.55, 0.15)),       // orange
        (0.38, (1.00, 0.86, 0.20)),       // jaune
        (0.49, (0.28, 0.86, 0.55)),       // vert
        (highLevel, (0.30, 0.70, 1.00)),  // bleu électrique
    ]

    static func color(level: Double) -> Color {
        let rgb = components(level: level)
        return Color(red: rgb.red, green: rgb.green, blue: rgb.blue)
    }

    static func components(level: Double) -> RGB {
        var previous = stops[0]
        for stop in stops {
            if level <= stop.level {
                let span = max(stop.level - previous.level, 0.0001)
                let t = min(max((level - previous.level) / span, 0), 1)
                return (previous.rgb.red + (stop.rgb.red - previous.rgb.red) * t,
                        previous.rgb.green + (stop.rgb.green - previous.rgb.green) * t,
                        previous.rgb.blue + (stop.rgb.blue - previous.rgb.blue) * t)
            }
            previous = stop
        }
        return previous.rgb
    }
}
