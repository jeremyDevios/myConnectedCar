import SwiftUI

/// Conteneur vertical rempli de liquide (batterie électrique ou réservoir
/// d'essence). Le liquide, d'une couleur unique, monte de bas en haut avec une
/// surface en vague. Le remplissage est animé de 0 vers `level` (piloté par le
/// temps réel, donc fiable à l'apparition comme à chaque mise à jour).
struct LiquidTankView: View {
    let level: Double          // 0…1
    let color: Color           // couleur unique du liquide
    var showsTerminal = false  // borne de batterie en haut
    var isCharging = false     // bulles animées (charge électrique réelle)
    var cornerRadius: CGFloat = 12

    @State private var startLevel: Double
    @State private var targetLevel: Double
    @State private var fillStartedAt: Date?

    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool
    @SwiftUI.Environment(\.scenePhase) private var scenePhase: ScenePhase

    private var charging: Bool { isCharging && !reduceMotion }
    private let fillDuration: TimeInterval = 1.4

    init(level: Double, color: Color, showsTerminal: Bool = false, isCharging: Bool = false, cornerRadius: CGFloat = 12) {
        self.level = level
        self.color = color
        self.showsTerminal = showsTerminal
        self.isCharging = isCharging
        self.cornerRadius = cornerRadius
        // Premier affichage : le liquide monte depuis zéro.
        _startLevel = State(initialValue: 0)
        _targetLevel = State(initialValue: min(max(level, 0), 1))
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || scenePhase != .active)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let phase = reduceMotion ? 0 : time * 2.0
            let displayLevel = currentLevel(at: context.date)
            // Vague amortie près du vide et du plein, pour ne pas fausser la lecture.
            let swell = min(1, min(displayLevel, 1 - displayLevel) * 8)

            VStack(spacing: 3) {
                if showsTerminal {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(.white.opacity(0.28))
                        .frame(width: 18, height: 5)
                }

                ZStack {
                    // Corps du réservoir (vide)
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .fill(.white.opacity(0.06))

                    // Couche arrière (atténuée) → épaisseur du liquide
                    Rectangle()
                        .fill(color)
                        .clipShape(WaveShape(progress: displayLevel, phase: phase, amplitude: 3 * swell))
                        .opacity(0.5)

                    // Couche avant (principale)
                    Rectangle()
                        .fill(color)
                        .clipShape(WaveShape(progress: displayLevel, phase: phase + .pi * 0.6, amplitude: 2.5 * swell))

                    // Bulles pendant la charge
                    if charging {
                        BubblesView(time: time, level: displayLevel)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(.white.opacity(0.12), lineWidth: 1.5)
                )
            }
        }
        .onAppear { if fillStartedAt == nil, !reduceMotion { fillStartedAt = Date() } }
        .onChange(of: level) { oldValue, newValue in
            if oldValue != newValue {
                restart(to: newValue)
            }
        }
    }

    /// Niveau affiché à l'instant `date` : interpolé de `startLevel` vers `targetLevel`
    /// avec une courbe easeOut cubique sur `fillDuration`.
    private func currentLevel(at date: Date) -> Double {
        guard let fillStartedAt, !reduceMotion else { return targetLevel }
        let elapsed = date.timeIntervalSince(fillStartedAt)
        let fraction = min(max(elapsed / fillDuration, 0), 1)
        let eased = 1 - pow(1 - fraction, 3)
        return startLevel + (targetLevel - startLevel) * eased
    }

    private func restart(to value: Double) {
        startLevel = currentLevel(at: Date())
        targetLevel = min(max(value, 0), 1)
        fillStartedAt = reduceMotion ? nil : Date()
    }
}

/// Batterie électrique : liquide d'une couleur unique selon le niveau.
struct LiquidBatteryView: View {
    let level: Double
    let isCharging: Bool

    var body: some View {
        LiquidTankView(
            level: level,
            color: Theme.batteryColor(level: level),
            showsTerminal: true,
            isCharging: isCharging
        )
    }
}

/// Réservoir d'essence vertical rempli de liquide orange.
struct FuelTankView: View {
    let level: Double

    var body: some View {
        LiquidTankView(
            level: level,
            color: Theme.fuel,
            showsTerminal: false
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
        for x in stride(from: 0.0, through: Double(rect.width), by: 2) {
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
