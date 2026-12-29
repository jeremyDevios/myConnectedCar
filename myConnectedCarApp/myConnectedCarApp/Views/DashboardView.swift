import SwiftUI

/// Écran principal : batterie, autonomie, charge, SoH, carburant, entretien,
/// verrouillage, dernier trajet, alertes, position.
struct DashboardView: View {
    @Bindable var model: DashboardModel
    @SwiftUI.Environment(\.scenePhase) private var scenePhase
    @State private var climate = ClimateModel(isActive: false)
    @State private var showClimateActivation = false

    var body: some View {
        ZStack {
            background

            ScrollView {
                VStack(spacing: 12) {
                    SyncStatusView(
                        state: model.syncState,
                        lastAttempt: model.lastSyncAttemptAt,
                        reportedAt: model.lastReportedAt,
                        warnings: model.secondaryWarnings
                    )

                    vehicleHero

                    EnergyLevelsPanel(model: model)
                        .id(model.refreshCount)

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

                    DebugLogView(log: NetworkDebugLog.shared.text) {
                        NetworkDebugLog.shared.clear()
                    }
                    DebugLogView("Debug InWebo", log: climate.debugLog) {
                        climate.clearDebug()
                    }

                    infoGrid
                    maintenanceRow
                    lastTripRow
                    tripsLink
                    alarmRow
                    ignitionRow
                    alertsRow
                    mapCard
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
                .accessibilityLabel(model.isLoading ? "Actualisation en cours" : "Actualiser")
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
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await model.load() }
            }
        }
    }

    // MARK: - Fond

    private var background: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            RadialGradient(
                colors: [Theme.fuel.opacity(0.14), .clear],
                center: .top, startRadius: 0, endRadius: 420
            )
            .ignoresSafeArea()
        }
    }

    // MARK: - Sections

    /// Marque → modèle → véhicule (photo API / 3D) avec halo + cercle au sol.
    private var vehicleHero: some View {
        VehicleHeroView(
            brand: model.brand,
            modelName: model.model,
            imageURL: model.pictureURL,
            modelURL: AppConfig.carModelURL
        )
    }

    private var infoGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
            StatCard(icon: "road.lanes",
                     title: "Kilométrage",
                     value: "\(Formatting.mileage(model.mileage)) km",
                     tint: Theme.textSecondary)
            StatCard(icon: "fuelpump",
                     title: "Carburant consommé",
                     value: model.totalFuelConsumedLiters.map { "\(Formatting.liters($0)) L" } ?? "—",
                     tint: Theme.fuel,
                     subtitle: fuelConsumedSubtitle)
            StatCard(icon: "heart.text.square",
                     title: "SoH",
                     value: "\(Formatting.percent(model.batteryHealthCapacity)) %",
                     tint: Theme.electric)
            StatCard(icon: "thermometer.medium",
                     title: "Température",
                     value: "\(Formatting.temperature(model.outsideTemperature))C",
                     tint: model.outsideTemperature ?? 0 < 10 ? Theme.cool : Theme.heat)
            StatCard(icon: "batteryblock",
                     title: "Batterie 12 V",
                     value: "\(Formatting.voltage(model.serviceBatteryVoltage)) V",
                     tint: Theme.cool)
            StatCard(icon: "battery.100percent.bolt",
                     title: "Limite de charge",
                     value: model.chargingLimitPercent.map { "\($0) %" } ?? "—",
                     tint: Theme.electric)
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

    // MARK: - Valeurs composées

    private var fuelConsumedSubtitle: String? {
        guard let km = model.estimatedTotalKilometers else { return nil }
        return "estim : \(Int(km.rounded()).formatted(.number.grouping(.automatic))) km"
    }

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
