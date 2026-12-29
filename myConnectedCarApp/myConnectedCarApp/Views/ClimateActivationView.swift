import SwiftUI

/// Écran d'activation OTP (SMS + PIN) pour la clim à distance — une seule fois.
struct ClimateActivationView: View {
    @Bindable var climate: ClimateModel
    @SwiftUI.Environment(\.dismiss) private var dismiss: DismissAction

    @State private var smsCode = ""
    @State private var pin = ""

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background.ignoresSafeArea()
                VStack(spacing: 18) {
                    Text("Activation de la clim à distance")
                        .font(.headline)
                    Text("Une seule fois : demandez un code SMS, puis saisissez-le avec un PIN de votre choix (4 chiffres).")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.center)

                    Button {
                        Task { await climate.requestSMS() }
                    } label: {
                        Text(climate.isRequestingSMS ? "Envoi…" : "Demander un code SMS")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(climate.isRequestingSMS)

                    TextField("Code SMS reçu", text: $smsCode)
                        .textContentType(.oneTimeCode)
                        .keyboardType(.numberPad)
                        .padding(12)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    SecureField("PIN (chiffres)", text: $pin)
                        .keyboardType(.numberPad)
                        .padding(12)
                        .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                    Button {
                        Task { await climate.activate(smsCode: smsCode, pin: pin) }
                    } label: {
                        Text("Activer")
                            .fontWeight(.semibold)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(smsCode.isEmpty || pin.isEmpty)

                    if let message = climate.message {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }

                    DebugLogView("Debug InWebo", log: climate.debugLog) {
                        climate.clearDebug()
                    }

                    Button(role: .destructive) {
                        climate.resetOTP()
                        smsCode = ""
                        pin = ""
                    } label: {
                        Label("Réinitialiser l'état OTP", systemImage: "arrow.counterclockwise")
                            .font(.footnote)
                    }
                    .buttonStyle(.bordered)

                    Spacer()
                }
                .padding(24)
            }
            .navigationTitle("Clim à distance")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("OK") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
