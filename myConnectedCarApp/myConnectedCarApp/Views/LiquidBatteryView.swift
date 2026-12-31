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
        TimelineView(.animation(minimumInterval: charging ? 1 / 60 : 1 / 30, paused: reduceMotion || scenePhase != .active)) { context in
            let time = context.date.timeIntervalSinceReferenceDate
            let phase = reduceMotion ? 0 : time * 2.0
            let displayLevel = currentLevel(at: context.date)
            // Vague amortie près du vide et du plein, pour ne pas fausser la lecture.
            let swell = min(1, min(displayLevel, 1 - displayLevel) * 8)
            let surface = WaveShape(progress: displayLevel, phase: phase + .pi * 0.6, amplitude: 2.5 * swell)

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
                        .clipShape(surface)

                    // Bulles pendant la charge
                    if charging {
                        BubblesView(time: time, surface: surface)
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

    /// Hauteur de la surface à l'abscisse `x`.
    nonisolated func surfaceY(at x: Double, in size: CGSize) -> Double {
        let level = min(max(progress, 0), 1)
        let wavelength = size.width / 1.4
        return (1 - level) * size.height + sin(x / wavelength + phase) * amplitude
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: surfaceY(at: 0, in: rect.size)))
        for x in stride(from: 0.0, through: Double(rect.width), by: 2) {
            path.addLine(to: CGPoint(x: x, y: surfaceY(at: x, in: rect.size)))
        }
        path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        path.closeSubpath()
        return path
    }
}

/// Bulles qui montent dans le liquide (pendant la charge) et s'effacent sous la surface.
struct BubblesView: View {
    let time: TimeInterval
    let surface: WaveShape

    private let count = 12

    var body: some View {
        Canvas { context, size in
            // Rien ne dépasse du liquide, même dans le creux d'une vague.
            context.clip(to: surface.path(in: CGRect(origin: .zero, size: size)))
            for index in 0..<count {
                draw(index, in: size, context: context)
            }
        }
        .allowsHitTesting(false)
    }

    private func draw(_ index: Int, in size: CGSize, context: GraphicsContext) {
        // Moins de bulles quand il y a peu de liquide ; elles apparaissent en fondu.
        let presence = min(max(surface.progress * Double(count) * 1.6 + 2 - Double(index), 0), 1)
        guard presence > 0 else { return }

        // La durée de montée ne dépend pas du niveau : sinon les bulles sauteraient
        // pendant l'animation de remplissage.
        let duration = 2.6 + scatter(index, 1) * 2.0
        let ascent = time / duration + scatter(index, 2)
        let cycle = ascent - ascent.rounded(.down)
        // Nouvelle colonne à chaque montée. Modulo : `sin` d'un très grand nombre perd en précision.
        let run = Int(ascent.rounded(.down).truncatingRemainder(dividingBy: 997))

        let radius = (1.1 + scatter(index, 3) * 1.7) * (0.7 + 0.3 * cycle)
        let sway = sin(cycle * 2 * .pi + Double(index)) * 1.8
        let margin = radius + 3
        let x = margin + scatter(index, 4 + run) * max(size.width - 2 * margin, 0) + sway

        let top = surface.surfaceY(at: x, in: size) + radius + 1
        let bottom = size.height + radius
        guard bottom > top else { return }
        let y = bottom - cycle * (bottom - top)

        // Invisible au début et à la fin du cycle : la boucle ne se voit pas.
        let fade = min(1, cycle / 0.15) * min(1, (1 - cycle) / 0.25)
        let bubble = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
        context.fill(Path(ellipseIn: bubble), with: .color(.white.opacity(0.55 * fade * presence)))
    }

    /// Valeur pseudo-aléatoire stable dans 0..<1.
    private func scatter(_ index: Int, _ salt: Int) -> Double {
        let value = sin(Double(index) * 12.9898 + Double(salt) * 78.233) * 43758.5453
        return value - value.rounded(.down)
    }
}

#Preview("Niveaux en charge") {
    HStack(spacing: 14) {
        ForEach([0.05, 0.15, 0.3, 0.45, 0.6, 0.9], id: \.self) { level in
            LiquidBatteryView(level: level, isCharging: true)
                .frame(width: 42, height: 104)
        }
    }
    .padding(40)
    .background(Theme.background)
}
