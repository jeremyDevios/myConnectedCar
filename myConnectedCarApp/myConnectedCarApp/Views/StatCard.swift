import SwiftUI

/// Petite carte de statistique (icône + valeur + libellé + sous-titre optionnel).
/// Quand un sous-titre est présent, les polices et l'espacement sont réduits pour
/// que la carte conserve la même hauteur que les autres.
struct StatCard: View {
    let icon: String
    let title: String
    let value: String
    let tint: Color
    var subtitle: String? = nil

    var body: some View {
        GlassCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: subtitle == nil ? 12 : 7) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(tint.opacity(0.16)))

                Text(value)
                    .font(subtitle == nil
                          ? .system(.title2, design: .rounded).weight(.semibold)
                          : .system(.subheadline, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                Text(title)
                    .font(subtitle == nil ? .caption : .caption2)
                    .foregroundStyle(Theme.textSecondary)

                if let subtitle {
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.7)
                }
            }
        }
    }
}
