import SwiftUI

/// Batterie verticale remplie de liquide (de bas en haut).
/// - Dégradé rouge → orange → jaune → vert selon la progression.
/// - Surface de liquide en vague sinusoïdale continue, sur deux couches
///   (technique « Water Drop Wave Form » de Kavsoft).
/// - Bulles qui montent pendant la charge réelle.
struct LiquidBatteryView: View {
    let level: Double      // 0…1
    let isCharging: Bool

    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool

    private var charging: Bool { isCharging && !reduceMotion }

    var body: some View {
        TimelineView(.animation) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let phase = reduceMotion ? 0 : time * 2.0

            VStack(spacing: 5) {
                // Borne (positive)
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(.white.opacity(0.28))
                    .frame(width: 44, height: 13)

                ZStack {
                    // Corps de la batterie (vide)
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(.white.opacity(0.06))

                    // Couche arrière (plus claire) → épaisseur du liquide
                    Rectangle()
                        .fill(liquidGradient)
                        .clipShape(WaveShape(progress: level, phase: phase, amplitude: 6))
                        .opacity(0.5)

                    // Couche avant (principale)
                    Rectangle()
                        .fill(liquidGradient)
                        .clipShape(WaveShape(progress: level, phase: phase + .pi * 0.6, amplitude: 5))

                    // Bulles pendant la charge
                    if charging {
                        BubblesView(time: time, level: level)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(.white.opacity(0.12), lineWidth: 1.5)
                )
            }
        }
    }

    private var liquidGradient: LinearGradient {
        LinearGradient(
            colors: [Theme.batteryRed, Theme.batteryOrange, Theme.batteryYellow, Theme.batteryGreen],
            startPoint: .bottom, endPoint: .top
        )
    }
}

/// Vague sinusoïdale simple : la surface du liquide à hauteur `progress`,
/// ondulée par une onde continue.
struct WaveShape: Shape {
    var progress: Double   // 0…1 (niveau de remplissage)
    var phase: Double      // décalage animé
    var amplitude: Double  // hauteur de la vague

    func path(in rect: CGRect) -> Path {
        let progress = min(max(progress, 0), 1)
        let surfaceY = (1 - progress) * rect.height
        let wavelength = rect.width / 1.4

        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: surfaceY))
        for x in stride(from: 0.0, through: Double(rect.width), by: 0.5) {
            let y = surfaceY + sin((x / wavelength) + phase) * amplitude
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        path.closeSubpath()
        return path
    }
}

/// Bulles qui montent dans le liquide (pendant la charge).
struct BubblesView: View {
    let time: TimeInterval
    let level: Double

    var body: some View {
        Canvas { context, size in
            let liquidHeight = size.height * level
            let count = 14
            for i in 0..<count {
                let t = Double(i) / Double(count)
                let riseSpeed = 0.2 + t * 0.15
                let cycle = (time * riseSpeed + t).truncatingRemainder(dividingBy: 1.0)
                let y = size.height - cycle * liquidHeight
                let x = (t * 0.9 + 0.05) * size.width + CGFloat(sin(time * 1.6 + Double(i))) * 4
                let radius = 1.5 + t * 2.5
                let opacity = 0.2 + 0.4 * (1 - cycle)
                let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(.white.opacity(opacity)))
            }
        }
        .allowsHitTesting(false)
    }
}
