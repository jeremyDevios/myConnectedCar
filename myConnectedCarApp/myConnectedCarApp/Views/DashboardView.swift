import SwiftUI
import MapKit

/// Écran principal : autonomie et énergie d'abord, puis commande, trajet, détails et position.
struct DashboardView: View {
    @Bindable var model: DashboardModel
    /// Bandeau du bas, pour les appareils sans Dynamic Island.
    var showsSyncBanner = true
    @State private var climate = ClimateModel(isActive: false)
    @State private var showsClimateActivation = false
    @State private var showsClimateConfirmation = false
    @State private var showsLogoutConfirmation = false
    @State private var showsDiagnostics = false
    @State private var showsPrices = false
    /// Le nom rejoint la barre quand l'en-tête sort de l'écran.
    @State private var showsBarTitle = false

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.background)
            .overlay(alignment: .bottom) {
                if showsSyncBanner {
                    SyncBanner(state: model.syncState, warnings: model.secondaryWarnings) {
                        Task { await model.recoverFromFailure() }
                    }
                }
            }
            .toolbar { toolbar }
            .navigationBarTitleDisplayMode(.inline)
            .task(id: climate.message) {
                guard climate.message != nil else { return }
                do {
                    try await Task.sleep(for: .seconds(8))
                    climate.message = nil
                } catch {}
            }
            .onChange(of: model.climateReport, initial: true) { _, report in
                climate.update(report)
            }
            .sheet(isPresented: $showsClimateActivation) {
                ClimateActivationView(climate: climate)
            }
            .sheet(isPresented: $showsDiagnostics) { DiagnosticsView() }
            .sheet(isPresented: $showsPrices) { PriceSettingsView() }
    }

    @ViewBuilder
    private var content: some View {
        if model.hasData {
            scrollContent
        } else if case .failure = model.syncState {
            ContentUnavailableView("Véhicule indisponible", systemImage: "car.side",
                                   description: Text("Les données apparaîtront dès que la synchronisation aboutira."))
        } else {
            DashboardSkeleton()
        }
    }

    private var scrollContent: some View {
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 20) {
                    VehicleHeroView(name: model.vehicleName, status: lockStatus, reportedAt: model.lastReportedAt,
                                    imageURL: model.pictureURL, modelURL: AppConfig.carModelURL)
                    // Même espace au-dessus et au-dessous du bouton de clim.
                    VStack(spacing: 16) {
                        EnergyLevelsPanel(model: model)

                        if model.isPlugged == true || model.isCharging {
                            ChargingStatusCard(status: model.chargingStatus, isPlugged: model.isPlugged,
                                               remainingSeconds: model.remainingChargeSeconds,
                                               endDate: model.chargeEndDate,
                                               rate: model.chargingRate, mode: model.chargingMode)
                                .transition(.opacity.combined(with: .scale(scale: 0.97)))
                        }
                        climateControl
                        tripsLink
                    }
                }
                details
                position
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, showsSyncBanner ? 96 : 32) // Dégage le bandeau flottant.
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
            .animation(.smooth, value: model.isPlugged)
        }
        .refreshable { await model.load() }
        .scrollEdgeEffectStyle(showsBarTitle ? .hard : .soft, for: .top)
        .onScrollGeometryChange(for: Bool.self) { geometry in
            geometry.contentOffset.y + geometry.contentInsets.top > 36
        } action: { _, isPastHeader in
            withAnimation(.easeOut(duration: 0.2)) { showsBarTitle = isPastHeader }
        }
    }

    // MARK: - Barre d'outils

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Text(model.vehicleName ?? "")
                .font(.headline)
                .lineLimit(1)
                .opacity(showsBarTitle ? 1 : 0)
                .accessibilityHidden(!showsBarTitle)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button("Synchroniser", systemImage: "arrow.clockwise") {
                Task { await model.load() }
            }
            .disabled(model.isLoading)
        }
        ToolbarItem(placement: .topBarTrailing) {
            Menu("Plus", systemImage: "ellipsis") {
                Button("Prix de l'énergie", systemImage: "eurosign.circle") { showsPrices = true }
                Button("Diagnostic", systemImage: "stethoscope") { showsDiagnostics = true }
                Button("Se déconnecter", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                    showsLogoutConfirmation = true
                }
            }
            .confirmationDialog("Se déconnecter ?", isPresented: $showsLogoutConfirmation, titleVisibility: .visible) {
                Button("Se déconnecter", role: .destructive) { model.logout() }
            } message: {
                Text("L'historique des trajets enregistré sur cet iPhone sera effacé.")
            }
        }
    }

    // MARK: - Climatisation

    private var climateControl: some View {
        VStack(spacing: 10) {
            PreconditioningButton(isActive: climate.isActive, isSending: climate.isSending) {
                if climate.isActivated {
                    showsClimateConfirmation = true
                } else {
                    showsClimateActivation = true
                }
            }
            .confirmationDialog(climate.isActive ? "Arrêter la climatisation ?" : "Lancer la climatisation ?",
                                isPresented: $showsClimateConfirmation, titleVisibility: .visible) {
                Button(climate.isActive ? "Arrêter" : "Lancer") {
                    Task {
                        await climate.toggle(vin: model.vin, customerID: model.customerID,
                                             programs: model.preconditioningPrograms) {
                            await model.refreshVehicleStatus()
                        }
                    }
                }
            } message: {
                if model.preconditioningPrograms == nil {
                    Text("La commande est envoyée à votre véhicule. Vos programmations de préchauffage n'ont pas été reçues : elles pourraient être effacées.")
                } else {
                    Text("La commande est envoyée à votre véhicule.")
                }
            }

            if climate.isAwaitingConfirmation {
                Label("En attente de confirmation du véhicule", systemImage: "hourglass")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .transition(.opacity)
            }

            if let message = climate.message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .multilineTextAlignment(.center)
                    .transition(.opacity)
            }
        }
        .animation(.smooth, value: climate.message)
        .animation(.smooth, value: climate.isAwaitingConfirmation)
    }

    // MARK: - Trajets

    private var tripsLink: some View {
        NavigationLink {
            TripsView(vehicleID: model.vehicleID)
        } label: {
            if let trip = model.lastTrip {
                LastTripCard(trip: trip, averageFuel: model.recentFuelAverage)
            } else {
                GlassCard {
                    HStack {
                        Text("Trajets").font(.headline)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
        }
        .buttonStyle(PressableStyle())
        .accessibilityHint("Ouvre l'historique et les statistiques")
    }

    // MARK: - Détails (une donnée absente n'est pas affichée)

    private var details: some View {
        VStack(spacing: 28) {
            TileSection(title: "Véhicule", tiles: vehicleTiles)
            TileSection(title: "Batteries", tiles: batteryTiles)
        }
    }

    private var vehicleTiles: [InfoTile] {
        var tiles: [InfoTile] = []
        if let count = model.activeAlertsCount, count > 0 {
            tiles.append(InfoTile(icon: "exclamationmark.triangle.fill", title: "Alertes actives",
                                  value: "\(count)", tint: Theme.batteryRed))
        }
        if let km = model.mileage {
            tiles.append(InfoTile(icon: "road.lanes", title: "Kilométrage", value: "\(Formatting.mileage(km)) km"))
        }
        let days = model.daysBeforeMaintenance.map { Int($0) }
        if let km = model.mileageBeforeMaintenance {
            tiles.append(InfoTile(icon: "wrench.and.screwdriver.fill", title: "Prochain entretien",
                                  value: "\(Formatting.mileage(km)) km",
                                  caption: days.map { String(localized: "ou dans \($0) j") }, tint: Theme.batteryAmber))
        } else if let days {
            tiles.append(InfoTile(icon: "wrench.and.screwdriver.fill", title: "Prochain entretien",
                                  value: String(localized: "\(days) j"), tint: Theme.batteryAmber))
        }
        if let temperature = model.outsideTemperature {
            tiles.append(InfoTile(icon: "thermometer.medium", title: "Extérieur",
                                  value: "\(Formatting.temperature(temperature))C",
                                  tint: temperature < 10 ? Theme.cool : Theme.heat))
        }
        if let liters = model.totalFuelConsumedLiters {
            tiles.append(InfoTile(icon: "fuelpump.fill", title: "Carburant",
                                  value: "\(Formatting.liters(liters)) L", caption: String(localized: "consommé au total"), tint: Theme.fuel))
        }
        if let on = model.isEngineOn {
            tiles.append(InfoTile(icon: "engine.combustion.fill", title: "Moteur",
                                  value: on ? String(localized: "En marche") : String(localized: "À l'arrêt"),
                                  tint: on ? Theme.heat : Theme.textPrimary))
        }
        if let active = model.isAlarmActive {
            tiles.append(InfoTile(icon: active ? "bell.fill" : "bell.slash.fill", title: "Alarme",
                                  value: active ? String(localized: "Activée") : String(localized: "Désactivée"),
                                  tint: active ? Theme.batteryRed : Theme.textPrimary))
        }
        return tiles
    }

    private var batteryTiles: [InfoTile] {
        var tiles: [InfoTile] = []
        if let health = model.batteryHealthCapacity {
            tiles.append(InfoTile(icon: "heart.fill", title: "État de santé", value: "\(Formatting.percent(health)) %",
                                  tint: Theme.batteryGreen, progress: health / 100))
        }
        if let limit = model.chargingLimitPercent {
            tiles.append(InfoTile(icon: "bolt.fill", title: "Limite de charge", value: "\(limit) %",
                                  tint: Theme.electric, progress: Double(limit) / 100))
        }
        if let level = model.serviceBatteryLevel {
            tiles.append(InfoTile(icon: "minus.plus.batteryblock.fill", title: "Batterie 12 V",
                                  value: "\(Formatting.percent(level)) %",
                                  tint: level < 50 ? Theme.batteryAmber : Theme.cool, progress: level / 100))
        }
        return tiles
    }

    private var lockStatus: String? {
        if model.areDoorsClosed == false { return String(localized: "Ouvrant mal fermé") }
        return model.isLocked.map { $0 ? String(localized: "Verrouillé") : String(localized: "Déverrouillé") }
    }

    // MARK: - Position

    @ViewBuilder
    private var position: some View {
        if let latitude = model.latitude, let longitude = model.longitude {
            Button {
                let item = MKMapItem(location: CLLocation(latitude: latitude, longitude: longitude), address: nil)
                item.name = model.vehicleName
                item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
            } label: {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("Position")
                            .font(.title3.weight(.semibold))
                        Spacer()
                        Label("Itinéraire", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Theme.textSecondary)
                    }
                    PositionMapView(latitude: latitude, longitude: longitude)
                }
                .contentShape(.rect)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Itinéraire vers le véhicule")
            .accessibilityHint("Ouvre Plans")
        }
    }
}

/// Squelette du premier chargement, calqué sur la mise en page finale.
private struct DashboardSkeleton: View {
    @State private var isDimmed = false
    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            block(width: 220, height: 32)
            Spacer().frame(height: 170)
            block(width: 170, height: 64)
            block(height: 8)
            block(height: 144)
            block(height: 56)
            Spacer()
        }
        .padding(20)
        .opacity(isDimmed ? 0.5 : 1)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.9).repeatForever(), value: isDimmed)
        .onAppear { isDimmed = !reduceMotion }
        .accessibilityElement()
        .accessibilityLabel("Chargement du véhicule")
    }

    private func block(width: CGFloat? = nil, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: min(height / 2, Radius.card), style: .continuous)
            .fill(Theme.surface)
            .frame(maxWidth: width ?? .infinity)
            .frame(height: height)
    }
}

#Preview {
    NavigationStack { DashboardView(model: DashboardModel()) }
        .preferredColorScheme(.dark)
}
