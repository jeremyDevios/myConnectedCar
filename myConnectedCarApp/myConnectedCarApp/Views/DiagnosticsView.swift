import SwiftUI

/// Journaux techniques, sortis de l'écran principal.
struct DiagnosticsView: View {
    @SwiftUI.Environment(\.dismiss) private var dismiss: DismissAction

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    let network = NetworkDebugLog.shared.text
                    let otp = InWeboOTP.shared.debugLog
                    if network.isEmpty && otp.isEmpty {
                        ContentUnavailableView("Aucun événement", systemImage: "doc.text.magnifyingglass")
                    }
                    DebugLogView(log: network) { NetworkDebugLog.shared.clear() }
                    DebugLogView("Journal InWebo", log: otp) { InWeboOTP.shared.clearDebugLog() }
                }
                .padding(20)
            }
            .background(Theme.background)
            .navigationTitle("Diagnostic")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
