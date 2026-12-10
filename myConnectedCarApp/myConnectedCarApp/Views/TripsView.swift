import SwiftUI
import Observation

enum TripPeriod: String, CaseIterable, Identifiable {
    case day1 = "1j"
    case week1 = "7j"
    case month1 = "1M"
    case total = "Total"
    var id: String { rawValue }

    var cutoff: Date? {
        let now = Date()
        switch self {
        case .day1: return Calendar.current.date(byAdding: .day, value: -1, to: now)
        case .week1: return Calendar.current.date(byAdding: .day, value: -7, to: now)
        case .month1: return Calendar.current.date(byAdding: .day, value: -30, to: now)
        case .total: return nil
        }
    }
}

enum TripDurationCategory {
    case short, medium, long

    static func forTrip(minutes: Double?) -> TripDurationCategory? {
        guard let minutes else { return nil }
        if minutes < 20 { return .short }
        if minutes <= 60 { return .medium }
        return .long
    }

    var label: String {
        switch self {
        case .short: return "Court"
        case .medium: return "Moyen"
        case .long: return "Long"
        }
    }

    var color: Color {
        switch self {
        case .short: return Theme.batteryGreen
        case .medium: return Theme.batteryAmber
        case .long: return Theme.heat
        }
    }
}

struct TripSummary {
    let distance: Double
    let duration: TimeInterval
    let avgFuelConsumption: Double?   // L/100 km
}

@MainActor
@Observable
final class TripsModel {
    private(set) var trips: [Trip] = []
    private(set) var isLoading = false
    var errorMessage: String?

    func load(vehicleID: String) async {
        isLoading = true
        defer { isLoading = false }

        // 1. Cache local d'abord (affichage immédiat, zéro appel API).
        let cached = TripStore.load(vehicleID: vehicleID)
        if !cached.isEmpty { trips = cached }

        do {
            // 2. Récupération incrémentale : uniquement les trajets plus récents
            //    que le plus récent déjà en cache.
            let newest = cached.sorted { ($0.startedDate ?? .distantPast) > ($1.startedDate ?? .distantPast) }.first
            let fetched = try await StellantisClient.shared.trips(vehicleID: vehicleID, since: newest?.startedAt)

            if !fetched.isEmpty || cached.isEmpty {
                trips = Self.merge(cached: cached, fetched: fetched)
                TripStore.save(trips, vehicleID: vehicleID)
            }
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// Fusionne cache + nouveaux trajets (dédoublonnés), triés du plus récent au plus ancien.
    private static func merge(cached: [Trip], fetched: [Trip]) -> [Trip] {
        var seen = Set<String>()
        var result: [Trip] = []
        let all = (fetched + cached).sorted { ($0.startedDate ?? .distantPast) > ($1.startedDate ?? .distantPast) }
        for trip in all where seen.insert(trip.identifier).inserted {
            result.append(trip)
        }
        return result
    }

    func summary(for period: TripPeriod) -> TripSummary {
        let filtered = trips.filter { trip in
            guard let cutoff = period.cutoff else { return true }
            guard let date = trip.startedDate else { return false }
            return date >= cutoff
        }
        let distance = filtered.compactMap(\.distance).reduce(0, +)
        let duration = filtered.compactMap(\.duration).reduce(0, +)

        let fuelPairs = filtered.compactMap { trip -> (consumption: Double, distance: Double)? in
            guard let d = trip.distance, d > 0,
                  let raw = trip.energyConsumptions?.first(where: { $0.type == "Fuel" })?.avgConsumption else { return nil }
            return (raw / 100, d)
        }
        let weightedDistance = fuelPairs.map(\.distance).reduce(0, +)
        let weightedConsumption = fuelPairs.map { $0.consumption * $0.distance }.reduce(0, +)
        let avgFuel = weightedDistance > 0 ? weightedConsumption / weightedDistance : nil

        return TripSummary(distance: distance, duration: duration, avgFuelConsumption: avgFuel)
    }
}

/// Écran « Trajets » : récap par période + historique.
struct TripsView: View {
    let vehicleID: String?

    @State private var model = TripsModel()
    @State private var period: TripPeriod = .total

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            if model.trips.isEmpty && !model.isLoading {
                ContentUnavailableView(
                    "Aucun trajet",
                    systemImage: "point.topleft.down.to.point.bottomright.curvepath",
                    description: Text(model.errorMessage ?? "Aucun trajet enregistré pour ce véhicule.")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: 14) {
                        TripSummaryView(summary: model.summary(for: period), period: $period)
                        ForEach(model.trips, id: \.identifier) { trip in
                            TripRow(trip: trip)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
                }
            }
        }
        .navigationTitle("Trajets")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let id = vehicleID { await model.load(vehicleID: id) }
        }
    }
}

/// Récapitulatif interactif (1j / 7j / 1M / Total) : km, temps, L/100 km.
struct TripSummaryView: View {
    let summary: TripSummary
    @Binding var period: TripPeriod

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 4) {
                ForEach(TripPeriod.allCases) { p in
                    Button {
                        period = p
                    } label: {
                        Text(p.rawValue)
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                            .background {
                                if period == p {
                                    Capsule().fill(.white.opacity(0.18))
                                }
                            }
                            .foregroundStyle(period == p ? .white : Theme.textSecondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(4)
            .background(Capsule().fill(.white.opacity(0.06)))

            HStack(spacing: 12) {
                statTile(icon: "road.lanes", value: "\(Formatting.kilometers(summary.distance))", label: "km")
                statTile(icon: "clock", value: Formatting.duration(summary.duration), label: "temps")
                statTile(icon: "fuelpump", value: summary.avgFuelConsumption.map { Formatting.oneDecimal($0) } ?? "—", label: "L/100 km")
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity)
        .glassEffectCard(cornerRadius: 22)
    }

    private func statTile(icon: String, value: String, label: String) -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }
}

struct TripRow: View {
    let trip: Trip

    private var minutes: Double? { trip.duration.map { $0 / 60 } }
    private var category: TripDurationCategory? { TripDurationCategory.forTrip(minutes: minutes) }

    var body: some View {
        GlassCard(cornerRadius: 20, padding: 16) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    if let date = trip.startedDate {
                        Text(date.formatted(.dateTime.day().month(.abbreviated).hour().minute()))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    if let category {
                        TripDurationBadge(category: category)
                    }
                    Spacer()
                    if let d = trip.distance {
                        Text("\(Formatting.kilometers(d)) km")
                            .font(.headline)
                            .monospacedDigit()
                    }
                }

                HStack(spacing: 12) {
                    if let dur = trip.duration {
                        Label(Formatting.duration(dur), systemImage: "clock")
                    }
                    if let f = trip.energyConsumptions?.first(where: { $0.type == "Fuel" })?.avgConsumption {
                        Label("\(Formatting.fuelConsumption(f)) L/100 km", systemImage: "fuelpump.fill")
                    }
                    if let e = trip.energyConsumptions?.first(where: { $0.type == "Electric" })?.avgConsumption {
                        Label("\(Formatting.electricConsumption(e)) kWh/100 km", systemImage: "bolt.fill")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }
}

/// Petite étiquette colorée selon la durée du trajet.
struct TripDurationBadge: View {
    let category: TripDurationCategory

    var body: some View {
        Text(category.label)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(category.color.opacity(0.18)))
            .foregroundStyle(category.color)
    }
}

extension View {
    /// Carte de verre pour une vue déjà composée (utilisée par le récap).
    func glassEffectCard(cornerRadius: CGFloat) -> some View {
        if #available(iOS 26, *) {
            return AnyView(self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius)))
        } else {
            return AnyView(self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)))
        }
    }
}
