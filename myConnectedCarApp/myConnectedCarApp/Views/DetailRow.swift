import SwiftUI

/// Ligne d'information pleine largeur (icône + titre + valeur à droite).
struct DetailRow: View {
    let icon: String
    let title: String
    let value: String
    let tint: Color

    var body: some View {
        GlassCard {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(tint.opacity(0.16)))

                Text(title)
                    .font(.headline)

                Spacer()

                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.trailing)
            }
        }
    }
}
