import SwiftUI

/// Anneau de batterie animé : pourcentage central, respiration et bulles
/// orbitant en vert pendant la charge.
struct BatteryRingView: View {
    let level: Double   // entre 0 et 1
    let percent: Int
    var isCharging = false

    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool

    private var color: Color { Theme.batteryColor(level: level) }
    private var charging: Bool { isCharging && !reduceMotion }

    var body: some View {
        ZStack {
            // Halo + bulles (animation continue, uniquement pendant la charge).
            TimelineView(.animation) { context in
                let time = context.date.timeIntervalSinceReferenceDate
                let pulse = charging ? (sin(time * 2.0) + 1) / 2 : 0.5

                ZStack {
                    Circle()
                        .fill(color.opacity(charging ? 0.10 + 0.10 * pulse : 0.15))
                        .frame(width: 254, height: 254)
                        .blur(radius: 44)
                        .scaleEffect(1 + (charging ? 0.04 * pulse : 0))

                    if charging {
                        OrbitingBubbles(time: time, color: Theme.batteryGreen)
                    }
                }
            }

            Circle()
                .stroke(Color.white.opacity(0.08), lineWidth: 16)

            Circle()
                .trim(from: 0, to: max(0.001, level))
                .stroke(
                    AngularGradient(colors: [color.opacity(0.55), color, color.opacity(0.55)], center: .center),
                    style: StrokeStyle(lineWidth: 16, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .spring(duration: 0.9, bounce: 0.2), value: level)

            VStack(spacing: 0) {
                Text("\(percent)")
                    .font(.system(size: 68, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(color)
                    .contentTransition(.numericText())
                    .animation(reduceMotion ? nil : .snappy, value: percent)
                Text("%")
                    .font(.title3.weight(.medium))
                    .foregroundStyle(Theme.textSecondary)
            }
        }
        .frame(width: 236, height: 236)
    }
}

/// Bulles vertes qui suivent l'anneau en sens horaire pendant la charge.
private struct OrbitingBubbles: View {
    let time: TimeInterval
    let color: Color
    private let count = 12

    var body: some View {
        Canvas { context, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = min(size.width, size.height) / 2 - 8
            for i in 0..<count {
                let angle = time * 1.2 + Double(i) * (2 * Double.pi / Double(count))
                let position = CGPoint(x: center.x + cos(angle) * radius,
                                       y: center.y + sin(angle) * radius)
                // Effet de traînée : plus le point est "devant", plus il est gros/opaque.
                let trail = Double(i) / Double(count)
                let bubbleRadius = 1.8 + 2.6 * trail
                let opacity = 0.12 + 0.55 * trail
                let rect = CGRect(x: position.x - bubbleRadius, y: position.y - bubbleRadius,
                                  width: bubbleRadius * 2, height: bubbleRadius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(color.opacity(opacity)))
            }
        }
        .frame(width: 236, height: 236)
        .allowsHitTesting(false)
    }
}
