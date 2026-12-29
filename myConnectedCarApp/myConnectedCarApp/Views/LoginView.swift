import SwiftUI

/// Écran de connexion au compte Stellantis (Citroën).
struct LoginView: View {
    @Bindable var model: DashboardModel
    @State private var showsDiagnostics = false

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()

            VStack(spacing: 22) {
                Spacer()

                Image(systemName: "car.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(.white)
                    .frame(width: 96, height: 96)
                    .glassCircle()

                VStack(spacing: 8) {
                    Text("myCar")
                        .font(.largeTitle.weight(.semibold))
                    Text("Connectez-vous à votre compte Citroën pour accéder à votre véhicule.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)
                }

                Spacer()

                Button {
                    Task { await model.login() }
                } label: {
                    HStack(spacing: 10) {
                        if model.isLoading {
                            ProgressView().tint(.black)
                        } else {
                            Image(systemName: "person.crop.circle.badge.checkmark")
                        }
                        Text(model.isLoading ? "Connexion…" : "Se connecter")
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.glassProminent)
                .disabled(model.isLoading)

                if let error = model.errorMessage {
                    Text(error)
                        .font(.footnote)
                        .foregroundStyle(Theme.batteryRed)
                        .multilineTextAlignment(.center)
                }

                if model.errorMessage != nil {
                    Button("Voir le diagnostic") { showsDiagnostics = true }
                        .font(.footnote)
                        .frame(minHeight: 44)
                }
            }
            .padding(28)
            .frame(maxWidth: 520)
        }
        .sheet(isPresented: $showsDiagnostics) { DiagnosticsView() }
    }
}

private extension View {
    /// Petit disque de verre pour une icône.
    func glassCircle() -> some View {
        if #available(iOS 26, *) {
            return AnyView(self.glassEffect(.regular, in: .circle))
        } else {
            return AnyView(self.background(.ultraThinMaterial, in: Circle()))
        }
    }
}
