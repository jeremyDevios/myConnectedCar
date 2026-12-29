import SwiftUI

/// Tableau « ce mois » contre « même mois l'an passé ».
struct YearComparisonCard: View {
    let trips: [(date: Date, trip: Trip)]
    let prices: EnergyPrices?

    /// Nombre de mois en arrière par rapport au mois courant.
    @State private var monthsBack = 0
    @SwiftUI.Environment(\.dynamicTypeSize) private var typeSize: DynamicTypeSize

    var body: some View {
        let calendar = Calendar.current
        let month = calendar.date(byAdding: .month, value: -monthsBack, to: Date()) ?? Date()
        let comparison = YearComparison(trips: trips, month: month)
        let oldest = trips.map(\.date).min() ?? Date()

        GlassCard(padding: 18) {
            VStack(alignment: .leading, spacing: 14) {
                Text("D'une année à l'autre")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)

                HStack {
                    Button("Mois précédent", systemImage: "chevron.left") { monthsBack += 1 }
                        .disabled(calendar.compare(month, to: oldest, toGranularity: .month) != .orderedDescending)
                    Spacer()
                    VStack(spacing: 2) {
                        Text(comparison.month.formatted(.dateTime.month(.wide)).capitalized)
                            .font(.subheadline.weight(.semibold))
                        if let day = comparison.throughDay {
                            Text("du 1 au \(day)")
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                    Spacer()
                    Button("Mois suivant", systemImage: "chevron.right") { monthsBack -= 1 }
                        .disabled(monthsBack == 0)
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)

                if comparison.previous.tripCount == 0 {
                    Text("Aucun trajet enregistré en \(monthName(comparison.previousMonth)). La comparaison s'affichera quand l'historique couvrira ce mois.")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                } else {
                    table(comparison)
                    if comparison.isPreviousIncomplete {
                        Label("Historique incomplet pour \(monthName(comparison.previousMonth))", systemImage: "info.circle")
                            .font(.caption)
                            .foregroundStyle(Theme.batteryAmber)
                    }
                }
            }
        }
    }

    private func monthName(_ date: Date) -> String {
        date.formatted(.dateTime.month(.wide).year())
    }

    private struct Row: Identifiable {
        let title: LocalizedStringResource
        let current: Double?
        let previous: Double?
        let format: (Double) -> String
        /// `true` : une baisse est une bonne nouvelle ; `nil` : sans jugement.
        var lowerIsBetter: Bool? = nil
        /// L'écart entre deux pourcentages se lit en points, pas en pourcentage.
        var isPercentage = false
        var id: String { "\(title.key)" }
    }

    private func rows(_ comparison: YearComparison) -> [Row] {
        let now = comparison.current, then = comparison.previous
        var rows = [
            Row(title: "Distance (km)", current: now.distance, previous: then.distance,
                format: { Formatting.kilometers($0) }),
            Row(title: "Trajets", current: Double(now.tripCount), previous: Double(then.tripCount),
                format: { Int($0).formatted() }),
            Row(title: "Essence (L)", current: now.fuelLiters, previous: then.fuelLiters,
                format: { Formatting.oneDecimal($0) }, lowerIsBetter: true),
            Row(title: "L/100 km", current: now.fuelPer100, previous: then.fuelPer100,
                format: { Formatting.oneDecimal($0) }, lowerIsBetter: true),
            Row(title: "Électrique (%)", current: now.electricShare.map { $0 * 100 },
                previous: then.electricShare.map { $0 * 100 },
                format: { "\(Int($0.rounded()))" }, lowerIsBetter: false, isPercentage: true)
        ]
        if let prices {
            rows.append(Row(title: "Coût (€)", current: EnergyCost(now, prices: prices).total,
                            previous: EnergyCost(then, prices: prices).total,
                            format: { Int($0.rounded()).formatted() }, lowerIsBetter: true))
        }
        return rows
    }

    @ViewBuilder
    private func table(_ comparison: YearComparison) -> some View {
        let currentYear = comparison.month.formatted(.dateTime.year())
        let previousYear = comparison.previousMonth.formatted(.dateTime.year())

        if typeSize.isAccessibilitySize {
            // Quatre colonnes ne tiennent plus : une métrique par bloc.
            VStack(alignment: .leading, spacing: 14) {
                ForEach(rows(comparison)) { row in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(row.title).font(.headline)
                        Text("\(currentYear) : \(row.current.map(row.format) ?? "–")")
                        Text("\(previousYear) : \(row.previous.map(row.format) ?? "–")")
                            .foregroundStyle(Theme.textSecondary)
                        change(row, month: comparison.month)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        } else {
            Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 10) {
                GridRow {
                    Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    Text(currentYear).fontWeight(.semibold)
                    Text(previousYear)
                    Text("Écart")
                }
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)

                ForEach(rows(comparison)) { row in
                    Divider().overlay(Theme.track)
                    GridRow {
                        Text(row.title)
                            .foregroundStyle(Theme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(row.current.map(row.format) ?? "–").fontWeight(.semibold)
                        Text(row.previous.map(row.format) ?? "–").foregroundStyle(Theme.textSecondary)
                        change(row, month: comparison.month)
                    }
                }
            }
            .font(.subheadline)
            .monospacedDigit()
        }
    }

    @ViewBuilder
    private func change(_ row: Row, month: Date) -> some View {
        if let current = row.current, let previous = row.previous, previous > 0 || row.isPercentage {
            let percent = row.isPercentage
                ? Int(current.rounded()) - Int(previous.rounded())
                : Int(((current - previous) / previous * 100).rounded())
            let color: Color = {
                guard percent != 0, let lowerIsBetter = row.lowerIsBetter else { return Theme.textSecondary }
                return (percent < 0) == lowerIsBetter ? Theme.batteryGreen : Theme.batteryAmber
            }()
            Text("\(percent > 0 ? "+" : "")\(percent) \(row.isPercentage ? "pts" : "%")")
                .fontWeight(.medium)
                .foregroundStyle(color)
        } else {
            Text("–").foregroundStyle(Theme.textSecondary)
        }
    }
}
