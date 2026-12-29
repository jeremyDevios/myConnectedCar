import SwiftUI

/// Autonomie totale en grand, barre combinée, puis batterie et essence côte à côte.
struct EnergyLevelsPanel: View {
    let model: DashboardModel

    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool
    @SwiftUI.Environment(\.dynamicTypeSize) private var typeSize: DynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            totalRange
            GlassCard {
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 24))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
                layout {
                    if model.stateOfCharge != nil { battery }
                    if model.fuelLevel != nil { fuel }
                }
            }
        }
    }

    // MARK: - Autonomie totale

    @ViewBuilder
    private var totalRange: some View {
        if let total = model.totalRange {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        AnimatedNumberView(value: Int(total.rounded()),
                                           font: .system(size: 68, weight: .semibold))
                            .tracking(-2)
                        Text("km")
                            .font(.title2.weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Text("Autonomie totale")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                .accessibilityElement(children: .combine)

                combinedBar
            }
        }
    }

    private var combinedBar: some View {
        GeometryReader { geo in
            HStack(spacing: 3) {
                Capsule().fill(Theme.fuel)
                    .frame(width: geo.size.width * model.fuelAutonomyFraction)
                Capsule().fill(Theme.electric)
                    .frame(width: geo.size.width * model.electricAutonomyFraction)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.track, in: .capsule)
        }
        .frame(height: 8)
        .animation(reduceMotion ? nil : .smooth(duration: 0.8), value: model.fuelAutonomyFraction)
        .animation(reduceMotion ? nil : .smooth(duration: 0.8), value: model.electricAutonomyFraction)
        .accessibilityHidden(true)
    }

    // MARK: - Batterie et essence

    private var battery: some View {
        gauge(title: "Batterie", percent: model.socPercent, range: model.electricRange,
              color: Theme.batteryColor(level: model.socProgress)) {
            LiquidBatteryView(level: model.socProgress, isCharging: model.isCharging)
        }
    }

    private var fuel: some View {
        gauge(title: "Essence", percent: model.fuelPercent, range: model.fuelRange, color: Theme.fuel) {
            FuelTankView(level: model.fuelProgress)
        }
    }

    private func gauge(title: LocalizedStringKey, percent: Int, range: Double?, color: Color,
                       @ViewBuilder tank: () -> some View) -> some View {
        HStack(spacing: 14) {
            tank()
                .frame(width: 42, height: 104)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                AnimatedNumberView(value: percent, suffix: " %", color: color, font: .title.weight(.semibold))
                if let range {
                    AnimatedNumberView(value: Int(range.rounded()), suffix: " km",
                                       font: .subheadline.weight(.medium))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
