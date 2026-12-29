import SwiftUI

/// Emplacement de la Dynamic Island en portrait, déduit de la marge haute.
struct DynamicIsland: Equatable {
    static let size = CGSize(width: 126, height: 37)
    let top: CGFloat

    /// Les iPhone à Dynamic Island ont une marge haute d'au moins 59 pt ; ceux à
    /// encoche restent sous 51 pt. En paysage la marge est nulle : pas d'île.
    init?(safeAreaTop: CGFloat) {
        guard UIDevice.current.userInterfaceIdiom == .phone, safeAreaTop >= 59 else { return nil }
        top = safeAreaTop - 48
    }
}

/// État de la synchronisation. La réussite s'efface seule après 5 s ; un échec reste
/// affiché jusqu'à une nouvelle tentative ou sa fermeture.
///
/// Avec une Dynamic Island, une capsule noire sort de l'île : compacte pendant la
/// synchronisation, déployée pour le résultat. Sinon, bandeau flottant en bas.
/// (iOS ne montre pas l'activité en direct d'une app tant qu'elle est à l'écran :
/// la capsule est donc dessinée par l'app elle-même.)
struct SyncBanner: View {
    let state: DashboardSyncState
    let warnings: [String]
    var island: DynamicIsland? = nil
    /// Vrai quand la capsule recouvre la barre d'état, qu'il faut alors masquer.
    var isCoveringStatusBar: Binding<Bool> = .constant(false)
    let retry: () -> Void

    static let successDuration: Duration = .seconds(5)

    @State private var isVisible = false
    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool

    private var isShown: Bool { isVisible && state != .idle }
    private var isExpanded: Bool { isShown && state != .loading }

    private var animation: Animation {
        reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.22)
    }

    var body: some View {
        Group {
            if let island {
                capsule(island)
            } else {
                floatingBanner
            }
        }
        .animation(animation, value: isShown)
        .animation(animation, value: state)
        .task(id: state) { await updateVisibility() }
        .onChange(of: isExpanded, initial: true) { _, expanded in
            isCoveringStatusBar.wrappedValue = island != nil && expanded
        }
        .onDisappear { isCoveringStatusBar.wrappedValue = false }
        .sensoryFeedback(trigger: state) { _, new in
            if case .failure = new { return .error }
            return nil
        }
    }

    /// `task(id:)` annule le minuteur précédent à chaque changement d'état.
    private func updateVisibility() async {
        guard case .success(let date) = state else {
            isVisible = state != .idle
            return
        }
        // La tâche repart quand l'écran réapparaît : une réussite déjà ancienne reste masquée.
        let remaining = Self.successDuration - .seconds(Date().timeIntervalSince(date))
        isVisible = remaining > .zero
        guard isVisible else { return }
        AccessibilityNotification.Announcement(message).post()
        do {
            try await Task.sleep(for: remaining)
            isVisible = false
        } catch {}
    }

    // MARK: - Dynamic Island

    private func capsule(_ island: DynamicIsland) -> some View {
        let size = DynamicIsland.size
        let isCompact = isShown && !isExpanded

        return VStack(spacing: 0) {
            // Rangée à hauteur de l'île : indicateurs de part et d'autre en mode compact.
            HStack {
                if isCompact {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Theme.electric)
                    Spacer()
                    Image(systemName: "car.side.fill")
                        .font(.footnote)
                        .foregroundStyle(Theme.electric)
                }
            }
            .padding(.horizontal, 6)
            .frame(height: size.height)

            if isExpanded {
                row
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .padding(.bottom, 16)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.85, anchor: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: isExpanded ? .infinity : size.width + (isCompact ? 52 : 0))
        .background(.black)
        .clipShape(.rect(cornerRadius: isExpanded ? 36 : size.height / 2, style: .continuous))
        .contentShape(.rect)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(isCompact ? message : "")
        .accessibilityIdentifier("sync-island")
        .padding(.horizontal, 11)
        .padding(.top, island.top)
        // Au repos la capsule se confond avec l'île ; elle s'efface une fois repliée.
        .opacity(isShown ? 1 : 0)
        .allowsHitTesting(isShown)
        .accessibilityHidden(!isShown)
        .frame(maxWidth: .infinity)
    }

    // MARK: - Bandeau (appareils sans Dynamic Island)

    private var floatingBanner: some View {
        ZStack {
            if isShown {
                row
                    .padding(.leading, 18)
                    .padding(.trailing, isFailure ? 10 : 20)
                    .padding(.vertical, isFailure ? 6 : 14)
                    .glassEffect(.regular.tint(Theme.background.opacity(0.75)), in: .rect(cornerRadius: Radius.card))
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier("sync-banner")
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    // MARK: - Contenu commun

    private var row: some View {
        HStack(spacing: 12) {
            icon
                .frame(width: 26, height: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(message)
                    .font(.subheadline.weight(.semibold))
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)

            if island != nil { Spacer(minLength: 0) }

            if isFailure {
                Button("Réessayer", action: retry)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.fuel)
                    .frame(minHeight: 44)
                Button { isVisible = false } label: {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 32, height: 44)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Fermer")
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .buttonStyle(.plain)
    }

    private var isFailure: Bool {
        if case .failure = state { return true }
        return false
    }

    @ViewBuilder
    private var icon: some View {
        switch state {
        case .idle: EmptyView()
        case .loading: ProgressView().controlSize(.small)
        case .success:
            Image(systemName: warnings.isEmpty ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.title2)
                .foregroundStyle(warnings.isEmpty ? Theme.batteryGreen : Theme.batteryAmber)
                .symbolEffect(.bounce, options: .nonRepeating, value: reduceMotion ? false : isVisible)
        case .failure:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundStyle(Theme.batteryRed)
        }
    }

    private var message: String {
        switch state {
        case .idle: return ""
        case .loading: return String(localized: "Synchronisation…")
        case .success:
            return warnings.isEmpty
                ? String(localized: "Synchronisation réussie")
                : String(localized: "Synchronisation partielle")
        case .failure: return String(localized: "Synchronisation impossible")
        }
    }

    private var detail: String? {
        switch state {
        case .failure(let reason): return reason
        case .success where !warnings.isEmpty: return warnings.joined(separator: "\n")
        default: return nil
        }
    }
}

#Preview("Dynamic Island") {
    SyncBanner(state: .success(Date()), warnings: [], island: DynamicIsland(safeAreaTop: 62)) {}
        .frame(maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
}

#Preview("Échec") {
    SyncBanner(state: .failure("Service Citroën indisponible (503)."), warnings: []) {}
        .preferredColorScheme(.dark)
}
