import SwiftUI

/// Écran principal : batterie, autonomie, charge, SoH, carburant, entretien,
/// verrouillage, dernier trajet, alertes, position.
struct DashboardView: View {
    @Bindable var model: DashboardModel
    @State private var climate = ClimateModel(isActive: false)
    @State private var showClimateActivation = false

    var body: some View {
        ZStack {
            background

            ScrollView {
                VStack(spacing: 18) {
                    header

                    if AppConfig.carModelURL != nil {
                        CarModelView(modelURL: AppConfig.carModelURL, imageURL: model.pictureURL)
                    }

                    hero

                    if model.isPlugged == true || model.isCharging {
                        ChargingStatusCard(
                            status: model.chargingStatus,
                            isPlugged: model.isPlugged,
                            remainingSeconds: model.remainingChargeSeconds,
                            rate: model.chargingRate,
                            mode: model.chargingMode
                        )
                    }

                    PreconditioningButton(isActive: climate.isActive, isSending: climate.isSending) {
                        Task {
                            if climate.isActivated {
                                await climate.toggle(vin: model.vin, customerID: model.customerID)
                            } else {
                                showClimateActivation = true
                            }
                        }
                    }
                    if let message = climate.message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                            .multilineTextAlignment(.center)
                    }

                    infoGrid
                    maintenanceRow
                    lastTripRow
                    tripsLink
                    fuelConsumedRow
                    lockRow
                    alarmRow
                    ignitionRow
                    alertsRow
                    mapCard
                    preconditioningCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .refreshable { await model.load() }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await model.load() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .symbolEffect(.rotate, value: model.isLoading)
                }
                .disabled(model.isLoading)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(role: .destructive) { model.logout() } label: {
                        Label("Se déconnecter", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .task { await model.load() }
        .onChange(of: model.isPreconditioningActive) { _, newValue in
            climate.update(isActive: newValue)
        }
        .sheet(isPresented: $showClimateActivation) {
            ClimateActivationView(climate: climate)
                .presentationDetents([.medium])
        }
    }

    // MARK: - Fond

    private var background: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            RadialGradient(
                colors: [Theme.batteryGreen.opacity(0.14), .clear],
                center: .top, startRadius: 0, endRadius: 420
            )
            .ignoresSafeArea()
        }
    }

    // MARK: - Sections

    private var header: some View {
        Text(model.lastFetchedAt.map { "Mis à jour \(Formatting.relativeTime($0))" } ?? " ")
            .font(.caption)
            .foregroundStyle(Theme.textSecondary)
    }

    /// Héro : batterie à liquide à gauche, groupe titre + voiture à droite.
    private var hero: some View {
        ZStack(alignment: .trailing) {
            // Groupe titre + voiture (colonne de droite, aligné sur l'avant)
            VStack(alignment: .leading, spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.brand ?? "")
                        .font(.headline)
                    Text(model.model ?? "")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }

                carArrivingImage
            }
            .offset(x: 90)

            // Batterie + % + autonomie (gauche, au premier plan)
            VStack(spacing: 14) {
                LiquidBatteryView(level: model.socProgress, isCharging: model.isCharging)
                    .frame(width: 138, height: 230)

                VStack(spacing: 4) {
                    Text("\(model.socPercent) %")
                        .font(.system(size: 40, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(Theme.batteryColor(level: model.socProgress))
                        .contentTransition(.numericText())
                        .animation(.snappy, value: model.socPercent)

                    Text("autonomie électrique")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)

                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(Formatting.kilometers(model.electricRange))
                            .font(.system(size: 26, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text("km")
                            .font(.headline)
                            .foregroundStyle(Theme.textSecondary)
                    }

                    if let total = model.totalRange {
                        Text("\(Formatting.kilometers(total)) km au total")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity)
        .clipped()
        .padding(.vertical, 8)
    }

    @ViewBuilder
    private var carArrivingImage: some View {
        if let url = model.pictureURL {
            AsyncImage(url: url) { phase in
                if case .success(let image) = phase {
                    image
                        .resizable()
                        .scaledToFit()
                }
            }
            .frame(width: 295, height: 295)
            .opacity(0.5)
            .allowsHitTesting(false)
        }
    }

    private var infoGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
            StatCard(icon: "battery.75percent",
                     title: "SoH · Niveau d'usure",
                     value: "\(Formatting.percent(model.batteryHealthCapacity)) %",
                     tint: Theme.batteryGreen)
            StatCard(icon: "fuelpump.fill",
                     title: "Carburant",
                     value: "\(Formatting.percent(model.fuelLevel)) %",
                     tint: Theme.batteryAmber)
            StatCard(icon: "thermometer.medium",
                     title: "Température",
                     value: "\(Formatting.temperature(model.outsideTemperature))C",
                     tint: model.outsideTemperature ?? 0 < 10 ? Theme.cool : Theme.heat)
            StatCard(icon: "road.lanes",
                     title: "Kilométrage",
                     value: "\(Formatting.mileage(model.mileage)) km",
                     tint: Theme.textSecondary)
            StatCard(icon: "car.battery",
                     title: "Batterie 12 V",
                     value: "\(Formatting.voltage(model.serviceBatteryVoltage)) V",
                     tint: Theme.cool)
            StatCard(icon: "battery.100percent.bolt",
                     title: "Limite de charge",
                     value: model.chargingLimitPercent.map { "\($0) %" } ?? "—",
                     tint: Theme.batteryGreen)
        }
    }

    @ViewBuilder
    private var maintenanceRow: some View {
        if model.mileageBeforeMaintenance != nil || model.daysBeforeMaintenance != nil {
            DetailRow(icon: "wrench.and.screwdriver",
                      title: "Entretien",
                      value: maintenanceValue,
                      tint: Theme.batteryAmber)
        }
    }

    @ViewBuilder
    private var lastTripRow: some View {
        if model.lastTripDistance != nil {
            DetailRow(icon: "point.topleft.down.to.point.bottomright.curvepath",
                      title: "Dernier trajet",
                      value: lastTripValue,
                      tint: Theme.cool)
        }
    }

    private var tripsLink: some View {
        NavigationLink {
            TripsView(vehicleID: model.vehicleID)
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "list.bullet.rectangle")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Theme.batteryGreen)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(Theme.batteryGreen.opacity(0.16)))
                Text("Historique des trajets")
                    .font(.headline)
                Spacer()
                Image(systemName: "chevron.right")
                    .foregroundStyle(Theme.textSecondary)
            }
            .padding(18)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassFrame(cornerRadius: 22)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var fuelConsumedRow: some View {
        if model.totalFuelConsumedLiters != nil || model.instantFuelConsumption != nil {
            DetailRow(icon: "fuelpump",
                      title: "Carburant consommé",
                      value: fuelConsumedValue,
                      tint: Theme.batteryAmber)
        }
    }

    @ViewBuilder
    private var lockRow: some View {
        if model.isLocked != nil || model.areDoorsClosed != nil {
            DetailRow(icon: model.isLocked == true ? "lock.fill" : "lock.open.fill",
                      title: "Verrouillage",
                      value: lockValue,
                      tint: model.isLocked == true ? Theme.batteryGreen : Theme.batteryAmber)
        }
    }

    @ViewBuilder
    private var alarmRow: some View {
        if let active = model.isAlarmActive {
            DetailRow(icon: "bell.badge",
                      title: "Alarme",
                      value: active ? "Activée" : "Désactivée",
                      tint: active ? Theme.batteryRed : Theme.textSecondary)
        }
    }

    @ViewBuilder
    private var ignitionRow: some View {
        if let on = model.isEngineOn {
            DetailRow(icon: "engine.combustion",
                      title: "Moteur",
                      value: on ? "En marche" : "À l'arrêt",
                      tint: on ? Theme.heat : Theme.textSecondary)
        }
    }

    @ViewBuilder
    private var alertsRow: some View {
        if let count = model.activeAlertsCount, count > 0 {
            DetailRow(icon: "exclamationmark.triangle",
                      title: "Alertes",
                      value: "\(count)",
                      tint: Theme.batteryRed)
        }
    }

    @ViewBuilder
    private var mapCard: some View {
        if let lat = model.latitude, let lon = model.longitude {
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 8) {
                        Image(systemName: "location.fill")
                            .foregroundStyle(Theme.batteryGreen)
                        Text("Position")
                            .font(.headline)
                    }
                    PositionMapView(latitude: lat, longitude: lon)
                }
            }
        }
    }

    @ViewBuilder
    private var preconditioningCard: some View {
        if let active = model.isPreconditioningActive {
            DetailRow(icon: "flame.fill",
                      title: "Préconditionnement",
                      value: active ? "En cours" : "Inactif",
                      tint: active ? Theme.heat : Theme.textSecondary)
        }
    }

    // MARK: - Valeurs composées

    private var maintenanceValue: String {
        var parts: [String] = []
        if let km = model.mileageBeforeMaintenance { parts.append("\(Formatting.mileage(km)) km") }
        if let d = model.daysBeforeMaintenance { parts.append("\(Int(d)) j") }
        return parts.joined(separator: " · ")
    }

    private var lastTripValue: String {
        var parts: [String] = []
        if let d = model.lastTripDistance { parts.append("\(Formatting.kilometers(d)) km") }
        if let dur = model.lastTripDuration { parts.append(Formatting.duration(dur)) }
        if let speed = model.lastTripAvgSpeed { parts.append("\(Formatting.speed(speed)) km/h moy.") }
        if let f = model.lastTripFuelConsumption { parts.append("\(Formatting.fuelConsumption(f)) L/100 km") }
        if let c = model.lastTripConsumption { parts.append("\(Formatting.electricConsumption(c)) kWh/100 km") }
        return parts.joined(separator: " · ")
    }

    private var fuelConsumedValue: String {
        var parts: [String] = []
        if let total = model.totalFuelConsumedLiters { parts.append("\(Formatting.liters(total)) L au total") }
        if let instant = model.instantFuelConsumption, instant > 0 { parts.append("\(Formatting.oneDecimal(instant)) L/100 km actuel") }
        return parts.joined(separator: " · ")
    }

    private var lockValue: String {
        var parts: [String] = []
        if let locked = model.isLocked { parts.append(locked ? "Verrouillé" : "Déverrouillé") }
        if let closed = model.areDoorsClosed { parts.append(closed ? "Portes fermées" : "Porte ouverte") }
        return parts.joined(separator: " · ")
    }
}

private extension View {
    /// Applique un cadre de verre (utilisé pour l'image du véhicule et les liens).
    func glassFrame(cornerRadius: CGFloat) -> some View {
        if #available(iOS 26, *) {
            return AnyView(self.glassEffect(.regular, in: .rect(cornerRadius: cornerRadius)))
        } else {
            return AnyView(self.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)))
        }
    }
}
