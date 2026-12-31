import SwiftUI
import Charts

/// Tableau de bord des trajets. Toucher une colonne affiche les chiffres de cette période.
struct TripStatisticsView: View {
    let trips: [Trip]
    let prices: EnergyPrices?
    let editPrices: () -> Void

    @State private var granularity: TripGranularity = .week
    @State private var offset = 0
    @State private var selection: Date?

    var body: some View {
        // Les dates sont analysées une seule fois, puis réparties dans les colonnes.
        let dated = trips.compactMap { trip in trip.startedDate.map { (date: $0, trip: trip) } }
        let window = TripWindow(trips: dated, granularity: granularity, offset: offset)
        let previous = TripWindow(trips: dated, granularity: granularity, offset: offset + 1)
        let selected = selection.flatMap { date in window.buckets.first { date >= $0.start && date < $0.end } }
        let stats = selected?.stats ?? window.stats
        // Comparer à une période que l'historique ne couvre qu'en partie donnerait un écart faux.
        let oldest = dated.map(\.date).min()
        let canGoBack = oldest.map { $0 < (window.buckets.first?.start ?? .distantPast) } ?? false
        let isComparable = oldest.map { $0 <= (previous.buckets.first?.start ?? .distantPast) } ?? false

        ScrollView {
            VStack(spacing: 16) {
                Picker("Pas de temps", selection: $granularity) {
                    ForEach(TripGranularity.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)

                navigator(window: window, selected: selected, canGoBack: canGoBack)
                distanceCard(window: window, previous: isComparable ? previous : nil, stats: stats, selected: selected)

                if stats.tripCount > 0 {
                    TileGrid(tiles: tiles(stats))
                    costCard(window: window, stats: stats, selected: selected)
                    if let share = stats.electricShare { energyCard(share: share, stats: stats) }
                    fuelCard(window: window, selected: selected)
                    consumptionCard(window: window, selected: selected)
                    habitsCard(trips: selected?.trips ?? window.trips)
                    lengthCard(trips: selected?.trips ?? window.trips)
                }
                YearComparisonCard(trips: dated, prices: prices)
                table(window)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .onChange(of: granularity) { offset = 0; selection = nil }
        .onChange(of: offset) { selection = nil }
        .sensoryFeedback(.selection, trigger: selected?.start)
    }

    // MARK: - Navigation dans le temps

    private func navigator(window: TripWindow, selected: TripBucket?, canGoBack: Bool) -> some View {
        HStack {
            Button("Période précédente", systemImage: "chevron.left") { offset += 1 }
                .disabled(!canGoBack)
            Spacer()
            VStack(spacing: 2) {
                Text(selected.map(label) ?? rangeLabel(window))
                    .font(.subheadline.weight(.semibold))
                if selected != nil {
                    Button("Voir toute la période") { selection = nil }
                        .font(.caption)
                        .foregroundStyle(Theme.fuel)
                }
            }
            Spacer()
            Button("Période suivante", systemImage: "chevron.right") { offset -= 1 }
                .disabled(offset == 0)
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
    }

    // MARK: - Distance

    private func distanceCard(window: TripWindow, previous: TripWindow?, stats: TripStats,
                              selected: TripBucket?) -> some View {
        let split = window.stats.hasElectricSplit
        return card("Distance") {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(Formatting.kilometers(stats.distance))
                    .font(.system(size: 44, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Text("km")
                    .font(.headline)
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                if selected == nil, let previous, previous.stats.distance > 0 {
                    delta(current: window.stats.distance, previous: previous.stats.distance)
                }
            }

            Chart {
                ForEach(window.buckets) { bucket in
                    if split {
                        bar(bucket, value: bucket.stats.electricDistance, series: "Électrique", selected: selected)
                        bar(bucket, value: bucket.stats.thermalDistance, series: "Essence", selected: selected)
                    } else {
                        bar(bucket, value: bucket.stats.distance, series: "Distance", selected: selected)
                    }
                }
            }
            .chartForegroundStyleScale(["Électrique": Theme.chartElectric, "Essence": Theme.chartFuel,
                                        "Distance": Theme.chartElectric])
            .chartLegend(.hidden)
            .modifier(TimeAxis(granularity: granularity, selection: $selection))
            .frame(height: 190)

            if split {
                HStack(spacing: 16) {
                    legend("Électrique", Theme.chartElectric)
                    legend("Essence", Theme.chartFuel)
                }
            }
        }
    }

    private func bar(_ bucket: TripBucket, value: Double, series: String, selected: TripBucket?) -> some ChartContent {
        BarMark(x: .value("Date", bucket.start, unit: granularity.component),
                y: .value("km", value), width: .ratio(0.62))
            .foregroundStyle(by: .value("Énergie", series))
            .cornerRadius(3)
            .opacity(selected == nil || selected?.start == bucket.start ? 1 : 0.35)
            .accessibilityLabel("\(label(bucket)), \(series)")
            .accessibilityValue("\(Formatting.kilometers(value)) kilomètres")
    }

    private func delta(current: Double, previous: Double) -> some View {
        let change = Int(((current - previous) / previous * 100).rounded())
        return VStack(alignment: .trailing, spacing: 0) {
            Label("\(abs(change)) %", systemImage: change >= 0 ? "arrow.up.right" : "arrow.down.right")
                .font(.subheadline.weight(.semibold))
            Text("vs période précédente")
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(change >= 0 ? "En hausse de \(change) % par rapport à la période précédente"
                                        : "En baisse de \(-change) % par rapport à la période précédente")
    }

    // MARK: - Chiffres clés

    private func tiles(_ stats: TripStats) -> [InfoTile] {
        var tiles = [
            InfoTile(icon: "fuelpump.fill", title: "Essence consommée",
                     value: "\(Formatting.oneDecimal(stats.fuelLiters)) L", tint: Theme.fuel),
            InfoTile(icon: "gauge.with.needle", title: "Moyenne essence",
                     value: stats.fuelPer100.map { "\(Formatting.oneDecimal($0)) L" } ?? "–",
                     caption: String(localized: "aux 100 km"), tint: Theme.fuel),
            InfoTile(icon: "point.topleft.down.to.point.bottomright.curvepath", title: "Trajets",
                     value: "\(stats.tripCount)",
                     caption: String(localized: "\(Formatting.oneDecimal(stats.distance / Double(max(stats.tripCount, 1)))) km en moyenne")),
            InfoTile(icon: "clock.fill", title: "Temps de conduite", value: Formatting.duration(stats.duration),
                     caption: stats.averageSpeed.map { String(localized: "\(Formatting.speed($0)) km/h en moyenne") })
        ]
        if let kwh = stats.kwhPer100 {
            tiles.append(InfoTile(icon: "bolt.fill", title: "Électricité consommée",
                                  value: "\(Formatting.oneDecimal(stats.electricKWh)) kWh", tint: Theme.electric))
            tiles.append(InfoTile(icon: "leaf.fill", title: "Moyenne électrique",
                                  value: "\(Formatting.oneDecimal(kwh)) kWh",
                                  caption: String(localized: "aux 100 km"), tint: Theme.electric))
        }
        return tiles
    }

    // MARK: - Coût

    private func costCard(window: TripWindow, stats: TripStats, selected: TripBucket?) -> some View {
        card("Coût de l'énergie") {
            if let prices {
                let cost = EnergyCost(stats, prices: prices)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Formatting.euros(cost.total))
                        .font(.system(size: 36, weight: .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    if stats.distance > 0 {
                        Text("soit \(Formatting.euros(cost.total / stats.distance * 100)) aux 100 km")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }

                Chart {
                    ForEach(window.buckets) { bucket in
                        let value = EnergyCost(bucket.stats, prices: prices)
                        costBar(bucket, value: value.electricity, series: "Électrique", selected: selected)
                        costBar(bucket, value: value.fuel, series: "Essence", selected: selected)
                    }
                }
                .chartForegroundStyleScale(["Électrique": Theme.chartElectric, "Essence": Theme.chartFuel])
                .chartLegend(.hidden)
                .modifier(TimeAxis(granularity: granularity, selection: $selection))
                .frame(height: 150)

                HStack {
                    legend("Électrique · \(Formatting.euros(cost.electricity))", Theme.chartElectric)
                    Spacer()
                    legend("Essence · \(Formatting.euros(cost.fuel))", Theme.chartFuel)
                }

                if let savings = cost.savings {
                    Divider().overlay(Theme.track)
                    savingsRow(savings, prices: prices)
                }
                Button("Modifier les prix", action: editPrices)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.fuel)
                    .frame(minHeight: 44)
            } else {
                Text("Ajoutez le prix du litre et du kWh pour voir vos dépenses et l'économie due à l'électrique.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
                Button(action: editPrices) {
                    Text("Saisir les prix")
                        .fontWeight(.semibold)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.glassProminent)
            }
        }
    }

    private func costBar(_ bucket: TripBucket, value: Double, series: String,
                         selected: TripBucket?) -> some ChartContent {
        BarMark(x: .value("Date", bucket.start, unit: granularity.component),
                y: .value("€", value), width: .ratio(0.62))
            .foregroundStyle(by: .value("Énergie", series))
            .cornerRadius(3)
            .opacity(selected == nil || selected?.start == bucket.start ? 1 : 0.35)
            .accessibilityLabel("\(label(bucket)), \(series)")
            .accessibilityValue(Formatting.euros(value))
    }

    private func savingsRow(_ savings: Double, prices: EnergyPrices) -> some View {
        let isGain = savings >= 0
        return VStack(alignment: .leading, spacing: 4) {
            Label(isGain ? "Économie grâce à l'électrique" : "Surcoût de l'électrique",
                  systemImage: isGain ? "leaf.fill" : "exclamationmark.circle.fill")
                .font(.subheadline.weight(.medium))
            Text(Formatting.euros(abs(savings)))
                .font(.title2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(isGain ? Theme.batteryGreen : Theme.batteryAmber)
            Text("Estimation, comparée à \(Formatting.oneDecimal(prices.referenceFuelPer100)) L/100 km sans électrique.")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: - Batterie ou essence

    private func energyCard(share: Double, stats: TripStats) -> some View {
        card("Batterie ou essence") {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("\(Int((share * 100).rounded())) %")
                    .font(.title.weight(.semibold))
                    .monospacedDigit()
                Text("des kilomètres en électrique")
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }
            EnergySplitBar(electricShare: share, height: 14)
            HStack {
                legend("Électrique · \(Formatting.kilometers(stats.electricDistance)) km", Theme.chartElectric)
                Spacer()
                legend("Essence · \(Formatting.kilometers(stats.thermalDistance)) km", Theme.chartFuel)
            }
        }
    }

    // MARK: - Carburant

    private func fuelCard(window: TripWindow, selected: TripBucket?) -> some View {
        card("Litres consommés") {
            Chart(window.buckets) { bucket in
                BarMark(x: .value("Date", bucket.start, unit: granularity.component),
                        y: .value("Litres", bucket.stats.fuelLiters), width: .ratio(0.62))
                    .foregroundStyle(Theme.chartFuel)
                    .cornerRadius(3)
                    .opacity(selected == nil || selected?.start == bucket.start ? 1 : 0.35)
                    .accessibilityLabel(label(bucket))
                    .accessibilityValue("\(Formatting.oneDecimal(bucket.stats.fuelLiters)) litres")
            }
            .modifier(TimeAxis(granularity: granularity, selection: $selection))
            .frame(height: 140)
        }
    }

    private func consumptionCard(window: TripWindow, selected: TripBucket?) -> some View {
        let points = window.buckets.filter { $0.stats.fuelPer100 != nil }
        return card("Consommation (L/100 km)") {
            if let average = window.stats.fuelPer100 {
                Text("Pointillés : moyenne de la période, \(Formatting.oneDecimal(average)) L")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            Chart {
                if let average = window.stats.fuelPer100 {
                    RuleMark(y: .value("Moyenne", average))
                        .foregroundStyle(Theme.textSecondary)
                        .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                }
                ForEach(points) { bucket in
                    let value = bucket.stats.fuelPer100 ?? 0
                    LineMark(x: .value("Date", bucket.start, unit: granularity.component), y: .value("L/100 km", value))
                        .foregroundStyle(Theme.chartFuel)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                    PointMark(x: .value("Date", bucket.start, unit: granularity.component), y: .value("L/100 km", value))
                        .foregroundStyle(Theme.chartFuel)
                        .symbolSize(selected?.start == bucket.start ? 140 : 50)
                        .accessibilityLabel(label(bucket))
                        .accessibilityValue("\(Formatting.oneDecimal(value)) litres aux 100 kilomètres")
                }
            }
            .chartXScale(domain: (window.buckets.first?.start ?? .now)...(window.buckets.last?.end ?? .now))
            .modifier(TimeAxis(granularity: granularity, selection: $selection))
            .frame(height: 140)
        }
    }

    // MARK: - Habitudes

    private func habitsCard(trips: [Trip]) -> some View {
        let calendar = Calendar.current
        let byDay = Dictionary(grouping: trips) { calendar.component(.weekday, from: $0.startedDate ?? .now) }
        let order = (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
        let days = order.map { day in
            (name: calendar.shortStandaloneWeekdaySymbols[day - 1],
             km: (byDay[day] ?? []).compactMap(\.distance).reduce(0, +))
        }
        return card("Jours de la semaine") {
            Chart(days, id: \.name) { day in
                BarMark(x: .value("Jour", day.name), y: .value("km", day.km), width: .ratio(0.55))
                    .foregroundStyle(Theme.textPrimary.opacity(0.55))
                    .cornerRadius(3)
                    .accessibilityValue("\(Formatting.kilometers(day.km)) kilomètres")
            }
            .chartYAxis { AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) }
            .frame(height: 110)
        }
    }

    private func lengthCard(trips: [Trip]) -> some View {
        let groups: [(category: TripDurationCategory, range: String)] = [
            (.short, String(localized: "moins de 20 min")), (.medium, String(localized: "20 à 60 min")),
            (.long, String(localized: "plus d'1 h"))
        ]
        let longest = trips.max { ($0.distance ?? 0) < ($1.distance ?? 0) }
        return card("Durée des trajets") {
            ForEach(groups, id: \.range) { group in
                let count = trips.filter {
                    TripDurationCategory.forTrip(minutes: $0.duration.map { $0 / 60 }) == group.category
                }.count
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(group.category.label).font(.subheadline.weight(.medium))
                        Text(group.range).font(.caption2).foregroundStyle(Theme.textSecondary)
                    }
                    .frame(width: 110, alignment: .leading)
                    GeometryReader { geometry in
                        Capsule()
                            .fill(Theme.textPrimary.opacity(0.55))
                            .frame(width: max(count > 0 ? 6 : 0, geometry.size.width * Double(count) / Double(max(trips.count, 1))))
                    }
                    .frame(height: 8)
                    Text("\(count)")
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .frame(minWidth: 32, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
            if let longest, let km = longest.distance, let date = longest.startedDate {
                Divider().overlay(Theme.track)
                Label("Plus long : \(Formatting.kilometers(km)) km, le \(date.formatted(.dateTime.day().month(.abbreviated)))",
                      systemImage: "trophy.fill")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    /// Les valeurs des graphiques, lisibles sans les lire sur les axes.
    private func table(_ window: TripWindow) -> some View {
        GlassCard {
            DisclosureGroup("Voir en tableau") {
                Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 8) {
                    GridRow {
                        Text("Période").gridColumnAlignment(.leading)
                        Text("km")
                        Text("Litres")
                        Text("L/100")
                        if prices != nil { Text("€") }
                    }
                    .foregroundStyle(Theme.textSecondary)
                    ForEach(window.buckets.reversed().filter { $0.stats.tripCount > 0 }) { bucket in
                        GridRow {
                            Text(label(bucket))
                            Text(Formatting.kilometers(bucket.stats.distance))
                            Text(Formatting.oneDecimal(bucket.stats.fuelLiters))
                            Text(bucket.stats.fuelPer100.map { Formatting.oneDecimal($0) } ?? "–")
                            if let prices {
                                Text(Formatting.oneDecimal(EnergyCost(bucket.stats, prices: prices).total))
                            }
                        }
                    }
                }
                .font(.caption)
                .monospacedDigit()
                .frame(maxWidth: .infinity)
                .padding(.top, 12)
            }
            .tint(Theme.textPrimary)
        }
    }

    // MARK: - Éléments partagés

    private func card(_ title: LocalizedStringKey, @ViewBuilder content: () -> some View) -> some View {
        GlassCard(padding: 18) {
            VStack(alignment: .leading, spacing: 12) {
                Text(title)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                content()
            }
        }
    }

    private func legend(_ text: LocalizedStringKey, _ color: Color) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9)
            Text(text).font(.caption).foregroundStyle(Theme.textSecondary)
        }
    }

    private func label(_ bucket: TripBucket) -> String {
        switch granularity {
        case .day: return bucket.start.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
        case .week: return String(localized: "Sem. du \(bucket.start.formatted(.dateTime.day().month(.abbreviated)))")
        case .month: return bucket.start.formatted(.dateTime.month(.wide).year())
        }
    }

    private func rangeLabel(_ window: TripWindow) -> String {
        guard let first = window.buckets.first, let last = window.buckets.last else { return "" }
        let style: Date.FormatStyle = granularity == .month
            ? .dateTime.month(.abbreviated).year()
            : .dateTime.day().month(.abbreviated)
        return "\(first.start.formatted(style)) – \(min(last.end.addingTimeInterval(-1), Date()).formatted(style))"
    }
}

/// Axes discrets et sélection d'une colonne au toucher, communs aux graphiques temporels.
private struct TimeAxis: ViewModifier {
    let granularity: TripGranularity
    @Binding var selection: Date?

    func body(content: Content) -> some View {
        content
            .chartXSelection(value: $selection)
            // Un toucher suffit, et la sélection reste après avoir levé le doigt.
            .chartGesture { proxy in
                SpatialTapGesture().onEnded { proxy.selectXValue(at: $0.location.x) }
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: granularity.component, count: granularity == .month ? 2 : 3)) { _ in
                    AxisValueLabel(format: granularity == .month
                                   ? .dateTime.month(.abbreviated)
                                   : .dateTime.day().month(.defaultDigits))
                }
            }
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { _ in
                    AxisGridLine().foregroundStyle(Theme.track)
                    AxisValueLabel()
                }
            }
    }
}
