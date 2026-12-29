import SwiftUI
#if os(iOS)
import BackgroundTasks
#endif

@main struct MyApp: App {
    @SwiftUI.Environment(\.scenePhase) private var scenePhase: ScenePhase

    private static let refreshTaskIdentifier = "app.vizualy.myConnectedCarApp.refresh"

    var body: some Scene {
        #if os(iOS)
        WindowGroup {
            ContentView()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                Task { await Self.scheduleRefresh() }
            }
        }
        .backgroundTask(.appRefresh(Self.refreshTaskIdentifier)) {
            await Self.performBackgroundRefresh()
        }
        #else
        WindowGroup {
            ContentView()
        }
        #endif
    }

    #if os(iOS)
    /// Planifie le prochain rafraîchissement en arrière-plan (au plus tôt dans 15 min).
    /// iOS choisit le moment réel selon l'usage, la batterie et le réseau : 15 min est un minimum.
    private static func scheduleRefresh() async {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        do {
            try await BGTaskScheduler.shared.submitTaskRequest(request)
        } catch {
            NetworkDebugLog.shared.record("BACKGROUND scheduling failed: \(error.localizedDescription)")
        }
    }

    /// Exécuté par le système : rafraîchit le statut, notifie le widget, replanifie.
    @MainActor
    private static func performBackgroundRefresh() async {
        // Replanifié d'abord : la chaîne survit si iOS interrompt cette exécution.
        await scheduleRefresh()
        StellantisAuth.shared.reloadIfNeeded()
        guard StellantisAuth.shared.isAuthenticated else { return }
        let model = DashboardModel()
        await model.refreshStatusForWidget()
    }
    #endif
}
