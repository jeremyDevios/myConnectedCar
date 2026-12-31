import SwiftUI
import Observation

enum TripPeriod: String, CaseIterable, Identifiable {
    case day1 = "24 h"
    case week1 = "7 j"
    case month1 = "30 j"
    case total = "Tout"
    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .day1: return String(localized: "24 h")
        case .week1: return String(localized: "7 j")
        case .month1: return String(localized: "30 j")
        case .total: return String(localized: "Tout")
        }
    }

    var title: String {
        switch self {
        case .day1: return String(localized: "Ces dernières 24 heures")
        case .week1: return String(localized: "Ces 7 derniers jours")
        case .month1: return String(localized: "Ces 30 derniers jours")
        case .total: return String(localized: "Depuis le début de l'historique")
        }
    }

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
        case .short: return String(localized: "Court")
        case .medium: return String(localized: "Moyen")
        case .long: return String(localized: "Long")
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

@MainActor
@Observable
final class TripsModel {
    private(set) var trips: [Trip] = []
    private(set) var isLoading = false
    var errorMessage: String?

    func load(vehicleID: String) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        // 1. Cache local d'abord (affichage immédiat, zéro appel API).
        // En démo les dates sont relatives au lancement : un cache serait périmé.
        let cached = DemoMode.isEnabled ? [] : TripStore.load(vehicleID: vehicleID)
        if !cached.isEmpty { trips = cached }

        do {
            // 2. Récupération incrémentale : uniquement les trajets plus récents
            //    que le plus récent déjà en cache.
            let newest = cached.sorted { ($0.startedDate ?? .distantPast) > ($1.startedDate ?? .distantPast) }.first
            let fetched = try await API.client.trips(vehicleID: vehicleID, since: newest?.startedAt)

            if !fetched.isEmpty || cached.isEmpty {
                trips = Self.merge(cached: cached, fetched: fetched)
                if !DemoMode.isEnabled { TripStore.save(trips, vehicleID: vehicleID) }
            }
            errorMessage = nil
        } catch where error.isCancellation {
            return
        } catch {
            errorMessage = error.userMessage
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

    func trips(for period: TripPeriod) -> [Trip] {
        guard let cutoff = period.cutoff else { return trips }
        return trips.filter { ($0.startedDate ?? .distantPast) >= cutoff }
    }
}

/// Écran « Trajets » : récap par période + historique.
struct TripsView: View {
    let vehicleID: String?

    @State private var model = TripsModel()
    @State private var period: TripPeriod = .total
    @State private var tab: Tab = .history
    @State private var showsPrices = false
    @AppStorage(PriceKeys.fuel) private var fuelPrice = PriceKeys.unset
    @AppStorage(PriceKeys.electricity) private var electricityPrice = PriceKeys.unset
    @AppStorage(PriceKeys.reference) private var referenceFuel = PriceKeys.unset

    /// `nil` tant que les deux prix ne sont pas saisis.
    private var prices: EnergyPrices? {
        EnergyPrices(fuel: fuelPrice, electricity: electricityPrice, reference: referenceFuel,
                     history: TripStats(model.trips))
    }

    private enum Tab: CaseIterable {
        case history, statistics

        var title: String {
            switch self {
            case .history: return String(localized: "Historique")
            case .statistics: return String(localized: "Statistiques")
            }
        }
    }

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            if model.trips.isEmpty {
                if model.isLoading {
                    ProgressView("Chargement des trajets…")
                } else {
                    ContentUnavailableView {
                        Label("Aucun trajet", systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                    } description: {
                        Text(model.errorMessage ?? String(localized: "Aucun trajet enregistré pour ce véhicule."))
                    } actions: {
                        Button("Réessayer") { Task { await reload() } }
                            .buttonStyle(.glass)
                    }
                }
            } else if tab == .history {
                history
            } else {
                TripStatisticsView(trips: model.trips, prices: prices) { showsPrices = true }
            }
        }
        .navigationTitle("Trajets")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("Vue", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .frame(width: 240)
            }
        }
        .sheet(isPresented: $showsPrices) { PriceSettingsView() }
        .task {
            await reload()
        }
    }

    private var history: some View {
        let trips = model.trips(for: period)
        return ScrollView {
            LazyVStack(spacing: 12) {
                Picker("Période", selection: $period) {
                    ForEach(TripPeriod.allCases) { Text($0.shortTitle).tag($0) }
                }
                .pickerStyle(.segmented)

                TripSummaryCard(stats: TripStats(trips), title: period.title, prices: prices)
                    .padding(.bottom, 8)
                if let error = model.errorMessage {
                    Text("Mise à jour impossible. \(error)")
                        .font(.footnote)
                        .foregroundStyle(Theme.batteryAmber)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if trips.isEmpty {
                    Text("Aucun trajet sur cette période")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.top, 40)
                }
                ForEach(trips, id: \.identifier) { trip in
                    TripRow(trip: trip)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .refreshable { await reload() }
    }

    /// Tâche indépendante : relâcher le geste ne doit pas annuler la requête.
    private func reload() async {
        guard let vehicleID else { return }
        await Task { await model.load(vehicleID: vehicleID) }.value
    }
}

struct TripRow: View {
    let trip: Trip

    private var minutes: Double? { trip.duration.map { $0 / 60 } }
    private var category: TripDurationCategory? { TripDurationCategory.forTrip(minutes: minutes) }

    var body: some View {
        GlassCard(cornerRadius: Radius.control, padding: 16) {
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
