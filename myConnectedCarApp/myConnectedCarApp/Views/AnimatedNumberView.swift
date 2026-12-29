import SwiftUI

/// Nombre dont les chiffres défilent vers la nouvelle valeur quand elle change.
struct AnimatedNumberView: View {
    let value: Int
    var suffix: String = ""
    var color: Color = .primary
    var font: Font = .body

    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool

    var body: some View {
        Text("\(value.formatted())\(suffix)")
            .font(font)
            .monospacedDigit()
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .contentTransition(reduceMotion ? .identity : .numericText(value: Double(value)))
            .animation(reduceMotion ? nil : .snappy(duration: 0.6), value: value)
    }
}
