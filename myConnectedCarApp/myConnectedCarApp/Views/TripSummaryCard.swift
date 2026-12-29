import SwiftUI

/// Résumé de la période affichée dans l'historique, en mots plutôt qu'en colonnes brutes.
struct TripSummaryCard: View {
    let stats: TripStats
    let title: String
    let prices: EnergyPrices?

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(Formatting.kilometers(stats.distance))
                            .font(.system(size: 44, weight: .semibold))
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        Text("km parcourus")
                            .font(.headline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Text(stats.tripCount > 1 ? "en \(stats.tripCount) trajets" : "en \(stats.tripCount) trajet")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                .accessibilityElement(children: .combine)

                Divider().overlay(Theme.track)

                VStack(spacing: 14) {
                    line("clock.fill", "Temps au volant", Formatting.duration(stats.duration))
                    line("fuelpump.fill", "Essence aux 100 km",
                         stats.fuelPer100.map { "\(Formatting.oneDecimal($0)) L" } ?? "–", tint: Theme.fuel)
                    if let prices {
                        line("eurosign", "Coût de l'énergie",
                             Formatting.euros(EnergyCost(stats, prices: prices).total))
                    }
                }

                if let share = stats.electricShare {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("\(Int((share * 100).rounded())) % des kilomètres en électrique")
                            .font(.subheadline.weight(.medium))
                        EnergySplitBar(electricShare: share)
                    }
                }
            }
        }
    }

    private func line(_ icon: String, _ title: LocalizedStringKey, _ value: String,
                      tint: Color = Theme.textPrimary) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.14), in: .circle)
                .accessibilityHidden(true)
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 8)
            Text(value)
                .font(.headline)
                .monospacedDigit()
        }
        .accessibilityElement(children: .combine)
    }
}
