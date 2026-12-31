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

/// État de la synchronisation. La réussite s'efface seule ; un échec reste affiché
/// jusqu'à une nouvelle tentative ou sa fermeture.
///
/// Avec une Dynamic Island, une capsule noire sort de l'île : compacte pendant la
/// synchronisation, petite bulle pour la réussite, panneau large seulement quand il y a
/// un détail à lire (échec, synchronisation partielle). Sinon, bandeau flottant en bas.
/// (iOS ne montre pas l'activité en direct d'une app tant qu'elle est à l'écran :
/// la capsule est donc dessinée par l'app elle-même.)
struct SyncBanner: View {
    let state: DashboardSyncState
    let warnings: [String]
    var island: DynamicIsland? = nil
    /// Vrai quand la capsule recouvre la barre d'état, qu'il faut alors masquer.
    var isCoveringStatusBar: Binding<Bool> = .constant(false)
    let retry: () -> Void

    private enum IslandLayout {
        case hidden, compact, bubble, panel
    }

    /// Largeur de la bulle de réussite : dépasse à peine de l'île, sans toucher à l'heure
    /// ni aux icônes de la barre d'état.
    private static let bubbleWidth: CGFloat = 188

    @State private var isVisible = false
    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool

    private var isShown: Bool { isVisible && state != .idle }

    private var layout: IslandLayout {
        guard isShown else { return .hidden }
        switch state {
        case .idle: return .hidden
        case .loading: return .compact
        case .success: return warnings.isEmpty ? .bubble : .panel
        case .failure: return .panel
        }
    }

    /// Une simple confirmation se lit d'un coup d'œil ; un détail demande plus de temps.
    private var successDuration: Duration {
        island != nil && warnings.isEmpty ? .seconds(3) : .seconds(5)
    }

    private var animation: Animation {
        guard !reduceMotion else { return .easeOut(duration: 0.2) }
        return layout == .bubble ? .spring(duration: 0.55, bounce: 0.38) : .spring(duration: 0.5, bounce: 0.22)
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
        .onChange(of: layout, initial: true) { _, layout in
            isCoveringStatusBar.wrappedValue = island != nil && layout == .panel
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
        let remaining = successDuration - .seconds(Date().timeIntervalSince(date))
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
        let layout = self.layout
        let shape = RoundedRectangle(cornerRadius: cornerRadius(for: layout), style: .continuous)

        return VStack(spacing: 0) {
            // Rangée à hauteur de l'île : indicateurs de part et d'autre en mode compact.
            HStack {
                if layout == .compact {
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

            if layout == .bubble {
                bubbleRow
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.5, anchor: .top).combined(with: .opacity))
            } else if layout == .panel {
                row
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .padding(.bottom, 16)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.85, anchor: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: maxWidth(for: layout))
        .background(.black)
        .clipShape(shape)
        .background {
            // Halo discret qui détache la bulle noire du fond presque noir.
            shape
                .stroke(Theme.batteryGreen, lineWidth: 2)
                .blur(radius: 5)
                .opacity(layout == .bubble ? 0.55 : 0)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(layout == .compact ? message : "")
        .accessibilityIdentifier("sync-island")
        .padding(.horizontal, 11)
        .padding(.top, island.top)
        // Au repos la capsule se confond avec l'île : elle s'y replie d'abord, puis s'efface.
        .animation(isShown || reduceMotion ? .easeOut(duration: 0.1) : .easeOut(duration: 0.15).delay(0.35)) {
            $0.opacity(isShown ? 1 : 0)
        }
        .allowsHitTesting(isShown)
        .accessibilityHidden(!isShown)
        .frame(maxWidth: .infinity)
    }

    private func maxWidth(for layout: IslandLayout) -> CGFloat {
        switch layout {
        case .hidden: return DynamicIsland.size.width
        case .compact: return DynamicIsland.size.width + 52
        case .bubble: return Self.bubbleWidth
        case .panel: return .infinity
        }
    }

    private func cornerRadius(for layout: IslandLayout) -> CGFloat {
        switch layout {
        case .hidden, .compact: return DynamicIsland.size.height / 2
        case .bubble: return 30
        case .panel: return 36
        }
    }

    /// Réussite : une coche qui se dessine et un mot, centrés sous l'île.
    private var bubbleRow: some View {
        HStack(spacing: 7) {
            DrawnCheckmark(isAnimated: !reduceMotion)
                .frame(width: 17, height: 17)
            Text("Synchronisé")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 18)
        .padding(.top, 1)
        .padding(.bottom, 12)
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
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
                Button(needsLogin ? "Se reconnecter" : "Réessayer", action: retry)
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

    private var needsLogin: Bool {
        if case .failure(_, needsLogin: true) = state { return true }
        return false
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
        case .failure(let reason, _): return reason
        case .success where !warnings.isEmpty: return warnings.joined(separator: "\n")
        default: return nil
        }
    }
}

/// Coche tracée à l'apparition : l'anneau se referme, puis la coche se dessine.
private struct DrawnCheckmark: View {
    let isAnimated: Bool

    @State private var ring: CGFloat = 0
    @State private var tick: CGFloat = 0

    private let stroke = StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)

    var body: some View {
        ZStack {
            Circle()
                .trim(from: 0, to: ring)
                .stroke(Theme.batteryGreen, style: stroke)
                .rotationEffect(.degrees(-90))
            CheckmarkShape()
                .trim(from: 0, to: tick)
                .stroke(Theme.batteryGreen, style: stroke)
        }
        .accessibilityHidden(true)
        .onAppear {
            guard isAnimated else {
                ring = 1
                tick = 1
                return
            }
            withAnimation(.easeInOut(duration: 0.4).delay(0.1)) { ring = 1 }
            withAnimation(.easeOut(duration: 0.25).delay(0.45)) { tick = 1 }
        }
    }
}

private struct CheckmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.29, y: rect.minY + rect.height * 0.52))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.44, y: rect.minY + rect.height * 0.67))
        path.addLine(to: CGPoint(x: rect.minX + rect.width * 0.71, y: rect.minY + rect.height * 0.35))
        return path
    }
}

/// Toucher l'écran relance le cycle synchronisation → réussite.
#Preview("Dynamic Island") {
    @Previewable @State var state: DashboardSyncState = .loading
    @Previewable @State var run = 0

    SyncBanner(state: state, warnings: [], island: DynamicIsland(safeAreaTop: 62)) {}
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Theme.background)
        .contentShape(.rect)
        .onTapGesture { run += 1 }
        .task(id: run) {
            state = .loading
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            state = .success(Date())
        }
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
}

#Preview("Dynamic Island : échec") {
    SyncBanner(state: .failure("Service Citroën indisponible (503)."), warnings: [], island: DynamicIsland(safeAreaTop: 62)) {}
        .frame(maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
}

#Preview("Échec") {
    SyncBanner(state: .failure("Service Citroën indisponible (503)."), warnings: []) {}
        .preferredColorScheme(.dark)
}
