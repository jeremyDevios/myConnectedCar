import SwiftUI

struct ContentView: View {
    @State private var model = DashboardModel()

    var body: some View {
        NavigationStack {
            Group {
                if model.isAuthenticated {
                    DashboardView(model: model)
                } else {
                    LoginView(model: model)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .preferredColorScheme(.dark)
    }
}

#Preview {
    ContentView()
}
