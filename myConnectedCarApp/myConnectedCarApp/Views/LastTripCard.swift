import SwiftUI

/// Résumé du dernier trajet : distance, déroulé dans le temps, énergie et comparaison.
struct LastTripCard: View {
    let trip: Trip
    /// Moyenne L/100 km des trajets récents, pour situer celui-ci.
    let averageFuel: Double?

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 16) {
                header
                figures
                if let start = trip.startedDate, let end = trip.endedDate {
                    timeline(start: start, end: end)
                }
                if let share = trip.electricShare {
                    energySplit(share)
                }
                if trip.fuelPer100 != nil || trip.kwhPer100 != nil {
                    consumption
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("Dernier trajet")
                .font(.headline)
            Spacer()
            if let date = trip.startedDate {
                TimelineView(.everyMinute) { _ in
                    Text(Formatting.relativeTime(date))
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .accessibilityHidden(true)
        }
    }

    private var figures: some View {
        HStack(alignment: .lastTextBaseline, spacing: 6) {
            Text(Formatting.oneDecimal(trip.distance))
                .font(.system(.largeTitle, weight: .semibold))
                .monospacedDigit()
            Text("km")
                .font(.headline)
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(Formatting.duration(trip.duration))
                    .font(.headline)
                    .monospacedDigit()
                if let speed = trip.averageSpeedKmh {
                    Text("\(Formatting.speed(speed)) km/h en moyenne")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    /// Départ et arrivée reliés par un trait.
    private func timeline(start: Date, end: Date) -> some View {
        HStack(spacing: 8) {
            Text(start, format: .dateTime.hour().minute())
            Circle().strokeBorder(Theme.textSecondary, lineWidth: 2).frame(width: 9, height: 9)
            Rectangle().fill(Theme.track).frame(height: 2)
            Image(systemName: "car.side.fill").foregroundStyle(Theme.textSecondary)
            Circle().fill(Theme.textPrimary).frame(width: 9, height: 9)
            Text(end, format: .dateTime.hour().minute())
        }
        .font(.caption.weight(.medium))
        .monospacedDigit()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("De \(start.formatted(date: .omitted, time: .shortened)) à \(end.formatted(date: .omitted, time: .shortened))")
    }

    private func energySplit(_ share: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            EnergySplitBar(electricShare: share)
            HStack {
                Label("\(Int((share * 100).rounded())) % électrique", systemImage: "bolt.fill")
                Spacer()
                Label("\(Int(((1 - share) * 100).rounded())) % essence", systemImage: "fuelpump.fill")
            }
            .font(.caption)
            .foregroundStyle(Theme.textSecondary)
        }
    }

    private var consumption: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 16) {
                if let fuel = trip.fuelPer100 {
                    Text("\(Formatting.oneDecimal(fuel)) L/100 km")
                }
                if let kwh = trip.kwhPer100 {
                    Text("\(Formatting.oneDecimal(kwh)) kWh/100 km")
                }
            }
            .font(.subheadline.weight(.medium))
            .monospacedDigit()

            if let comparison {
                Label(comparison.text, systemImage: comparison.icon)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(comparison.color)
            }
        }
    }

    private var comparison: (text: String, icon: String, color: Color)? {
        guard let fuel = trip.fuelPer100, let average = averageFuel, average > 0 else { return nil }
        let change = Int(((fuel - average) / average * 100).rounded())
        if abs(change) < 5 {
            return (String(localized: "Dans votre moyenne"), "equal.circle.fill", Theme.textSecondary)
        }
        return change < 0
            ? (String(localized: "\(-change) % plus sobre que votre moyenne"), "leaf.fill", Theme.batteryGreen)
            : (String(localized: "\(change) % au-dessus de votre moyenne"), "arrow.up.right.circle.fill", Theme.batteryAmber)
    }
}

/// Barre à deux segments : part électrique puis part essence.
struct EnergySplitBar: View {
    let electricShare: Double
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geometry in
            let gap: CGFloat = electricShare > 0 && electricShare < 1 ? 2 : 0
            HStack(spacing: gap) {
                Rectangle().fill(Theme.chartElectric)
                    .frame(width: max(0, (geometry.size.width - gap) * electricShare))
                Rectangle().fill(Theme.chartFuel)
            }
            .clipShape(.capsule)
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}
