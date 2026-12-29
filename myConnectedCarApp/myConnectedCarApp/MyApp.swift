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
                Self.scheduleRefresh()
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
    /// Planifie le prochain rafraîchissement en arrière-plan (au plus tôt ~45 min).
    private static func scheduleRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTaskIdentifier)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 45 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    /// Exécuté par le système : rafraîchit le statut, notifie le widget, replanifie.
    @MainActor
    private static func performBackgroundRefresh() async {
        defer { scheduleRefresh() }
        guard StellantisAuth.shared.isAuthenticated else { return }
        let model = DashboardModel()
        await model.refreshStatusForWidget()
    }
    #endif
}
