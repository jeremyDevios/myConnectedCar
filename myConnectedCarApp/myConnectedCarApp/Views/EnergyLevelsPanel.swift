import SwiftUI

/// Panneau « Hybride · Niveaux d'énergie » (inspiré du prototype) :
/// - deux colonnes : batterie (réservoir vertical + %) et essence (réservoir + %) ;
/// - barre d'autonomie totale combinée (orange = essence, bleu = électrique).
struct EnergyLevelsPanel: View {
    let model: DashboardModel

    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool

    var body: some View {
        GlassCard(cornerRadius: 24, padding: 20) {
            VStack(alignment: .leading, spacing: 18) {
                header
                energyColumns
                autonomySection
            }
        }
    }

    // MARK: - En-tête

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.fuel)
            Text("Hybride • Niveaux d'énergie")
                .font(.headline)
        }
    }

    // MARK: - Batterie + essence (2 colonnes)

    private var energyColumns: some View {
        HStack(alignment: .top, spacing: 20) {
            batteryColumn
            essenceColumn
        }
    }

    private var batteryColumn: some View {
        HStack(alignment: .top, spacing: 12) {
            LiquidBatteryView(level: model.socProgress, isCharging: model.isCharging)
                .frame(width: 46, height: 118)
            VStack(alignment: .leading, spacing: 4) {
                Text("Batterie")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                AnimatedNumberView(
                    value: model.socPercent,
                    suffix: " %",
                    color: Theme.batteryColor(level: model.socProgress),
                    font: .system(size: 26, weight: .bold, design: .rounded)
                )
                Text("Autonomie :")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                Text("\(Formatting.kilometers(model.electricRange)) km")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy, value: model.electricRange)
                statusPill
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var essenceColumn: some View {
        HStack(alignment: .top, spacing: 12) {
            FuelTankView(level: model.fuelProgress)
                .frame(width: 46, height: 118)
            VStack(alignment: .leading, spacing: 4) {
                Text("Essence")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.textSecondary)
                AnimatedNumberView(
                    value: model.fuelPercent,
                    suffix: " %",
                    color: Theme.fuel,
                    font: .system(size: 26, weight: .bold, design: .rounded)
                )
                Text("Autonomie :")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                Text("\(Formatting.kilometers(model.fuelRange)) km")
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy, value: model.fuelRange)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - Statut de charge (label entouré, sans icône)

    private var statusPill: some View {
        Text(statusText)
            .font(.caption.weight(.semibold))
            .foregroundStyle(statusTextColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(statusBackground)
            .clipShape(Capsule())
    }

    private var statusText: String {
        if model.isCharging { return "En charge" }
        if model.isPlugged == true { return "Branché" }
        return "Débranché"
    }

    private var statusTextColor: Color {
        if model.isCharging { return .white }
        if model.isPlugged == true { return .black }
        return Theme.textSecondary
    }

    @ViewBuilder
    private var statusBackground: some View {
        if model.isCharging {
            chargingBackground
        } else if model.isPlugged == true {
            Color.white.opacity(0.22)
        } else {
            Color.clear
        }
    }

    /// Fond vert dégradé « respiration » pendant la charge.
    private var chargingBackground: some View {
        TimelineView(.animation) { context in
            let pulse = reduceMotion
                ? 0.5
                : (sin(context.date.timeIntervalSinceReferenceDate * 2.0) + 1) / 2
            Capsule()
                .fill(
                    LinearGradient(
                        colors: [
                            Color(red: 0.15, green: 0.78, blue: 0.45).opacity(0.55 + 0.40 * pulse),
                            Color(red: 0.35, green: 0.92, blue: 0.60).opacity(0.50 + 0.40 * pulse)
                        ],
                        startPoint: .leading, endPoint: .trailing
                    )
                )
        }
    }

    // MARK: - Autonomie totale (barre combinée)

    private var autonomySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 8) {
                    Image(systemName: "road.lanes")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.fuel)
                    Text("Autonomie totale")
                        .font(.subheadline.weight(.semibold))
                }
                Spacer()
                Text("\(Formatting.kilometers(model.totalRange)) / \(Formatting.kilometers(model.totalFullRange)) km")
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy, value: model.totalRange)
            }

            Text("dont \(Formatting.kilometers(model.fuelRange)) / \(Formatting.kilometers(model.fullFuelRange)) (Essence) • \(Formatting.kilometers(model.electricRange)) / \(Formatting.kilometers(model.fullElectricRange)) (Électrique)")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)

            combinedBar

            legend
        }
    }

    private var combinedBar: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(.white.opacity(0.08))

                HStack(spacing: 2) {
                    if model.fuelAutonomyFraction > 0.0005 {
                        Capsule()
                            .fill(LinearGradient(colors: [Theme.fuel, Theme.fuelLight],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: width * model.fuelAutonomyFraction)
                    }
                    if model.electricAutonomyFraction > 0.0005 {
                        Capsule()
                            .fill(Theme.electric)
                            .frame(width: width * model.electricAutonomyFraction)
                    }
                }
            }
        }
        .frame(height: 14)
        .animation(.snappy, value: model.fuelAutonomyFraction)
        .animation(.snappy, value: model.electricAutonomyFraction)
    }

    private var legend: some View {
        HStack(spacing: 16) {
            legendItem(color: Theme.fuel,
                       text: "Essence \(fraction(model.fuelAutonomyFraction)) %")
            legendItem(color: Theme.electric,
                       text: "Électrique \(fraction(model.electricAutonomyFraction)) %")
        }
    }

    private func legendItem(color: Color, text: String) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(text)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .monospacedDigit()
        }
    }

    private func fraction(_ value: Double) -> String {
        (value * 100).formatted(.number.precision(.fractionLength(1)))
    }
}
