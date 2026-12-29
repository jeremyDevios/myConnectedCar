import SwiftUI

/// Nombre qui s'incrémente de 0 vers sa cible (0, 1, 2, …) avec une décélération
/// en fin de course. Piloté par le temps réel (TimelineView), donc fiable à
/// l'apparition comme à chaque mise à jour.
struct AnimatedNumberView: View {
    let value: Int
    var suffix: String = ""
    var color: Color
    var font: Font = .body

    @State private var target: Int
    @State private var startedAt: Date?

    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool

    private let duration: TimeInterval = 0.9

    init(value: Int, suffix: String = "", color: Color = Color.primary, font: Font = .body) {
        self.value = value
        self.suffix = suffix
        self.color = color
        self.font = font
        _target = State(initialValue: value)
    }

    var body: some View {
        TimelineView(.animation) { context in
            Text("\(currentValue(at: context.date))\(suffix)")
                .font(font)
                .monospacedDigit()
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .onChange(of: value) { oldValue, newValue in
            if oldValue != newValue {
                restart()
            }
        }
    }

    private func currentValue(at date: Date) -> Int {
        guard let startedAt, !reduceMotion else { return target }
        let elapsed = date.timeIntervalSince(startedAt)
        let fraction = min(max(elapsed / duration, 0), 1)
        // easeOut cubique : départ rapide, décélération sur la fin.
        let eased = 1 - pow(1 - fraction, 3)
        return Int(round(Double(target) * eased))
    }

    private func restart() {
        target = value
        startedAt = reduceMotion ? nil : Date()
    }
}
