import SwiftUI

struct ContentView: View {
    @State private var model = DashboardModel()
    @SwiftUI.Environment(\.scenePhase) private var scenePhase: ScenePhase
    @State private var island: DynamicIsland?
    @State private var islandCoversStatusBar = false

    var body: some View {
        NavigationStack {
            if model.isAuthenticated {
                DashboardView(model: model, showsSyncBanner: island == nil)
            } else {
                LoginView(model: model)
            }
        }
        .tint(Theme.textPrimary)
        .preferredColorScheme(.dark)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: {
            island = DynamicIsland(safeAreaTop: $0)
        }
        // Au-dessus de la navigation : visible aussi sur l'écran Trajets.
        .overlay(alignment: .top) {
            if let island, model.isAuthenticated {
                SyncBanner(state: model.syncState, warnings: model.secondaryWarnings, island: island,
                           isCoveringStatusBar: $islandCoversStatusBar) {
                    Task { await model.recoverFromFailure() }
                }
                .ignoresSafeArea()
            }
        }
        .statusBarHidden(islandCoversStatusBar)
        // Au niveau racine : la synchro continue aussi sur les écrans poussés (Trajets).
        .task(id: model.isAuthenticated && scenePhase == .active) {
            if model.isAuthenticated, scenePhase == .active { await model.runAutoSync() }
        }
        .task(id: model.isAuthenticated && scenePhase == .active) {
            if model.isAuthenticated, scenePhase == .active { await model.resyncWhenNetworkReturns() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.refreshAuthentication() }
        }
    }
}

#Preview {
    ContentView()
}
