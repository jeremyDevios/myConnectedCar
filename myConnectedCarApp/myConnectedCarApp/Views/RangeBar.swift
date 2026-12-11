import SwiftUI

/// Barre de progression horizontale animée (autonomie électrique ou essence).
/// Le remplissage progresse de 0 vers `progress` (piloté par le temps réel) et
/// le kilométrage s'incrémente à l'apparition.
struct RangeBar: View {
    let icon: String
    let title: String
    let kilometers: Double?
    let progress: Double   // 0…1 (cible)
    let color: Color

    @State private var targetProgress: Double = 0
    @State private var fillStartedAt: Date?

    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool

    private let fillDuration: TimeInterval = 1.1

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(color)
                    Text(title)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                Spacer()
                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    if let km = kilometers {
                        AnimatedNumberView(
                            value: Int(km.rounded()),
                            font: .system(.headline, design: .rounded).weight(.bold)
                        )
                        Text("km")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    } else {
                        Text("—")
                            .font(.system(.headline, design: .rounded).weight(.bold))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }

            TimelineView(.animation) { context in
                let displayProgress = currentProgress(at: context.date)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(.white.opacity(0.08))
                        Capsule()
                            .fill(color)
                            .frame(width: max(0, geo.size.width * displayProgress))
                    }
                }
                .frame(height: 12)
            }
        }
        .onAppear { restart(to: progress) }
        .onChange(of: progress) { _, newValue in restart(to: newValue) }
    }

    private func currentProgress(at date: Date) -> Double {
        guard let fillStartedAt, !reduceMotion else { return targetProgress }
        let elapsed = date.timeIntervalSince(fillStartedAt)
        let fraction = min(max(elapsed / fillDuration, 0), 1)
        let eased = 1 - pow(1 - fraction, 3)
        return targetProgress * eased
    }

    private func restart(to value: Double) {
        targetProgress = min(max(value, 0), 1)
        fillStartedAt = reduceMotion ? nil : Date()
    }
}
