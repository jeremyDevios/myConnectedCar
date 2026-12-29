import SwiftUI

/// Écran d'activation OTP (SMS + PIN) pour la clim à distance, une seule fois.
struct ClimateActivationView: View {
    @Bindable var climate: ClimateModel
    @SwiftUI.Environment(\.dismiss) private var dismiss: DismissAction

    @State private var smsCode = ""
    @State private var pin = ""
    @State private var showsResetConfirmation = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button(climate.isRequestingSMS ? "Envoi…" : "Recevoir un code par SMS") {
                        Task { await climate.requestSMS() }
                    }
                    .disabled(climate.isRequestingSMS)
                } footer: {
                    Text("À faire une seule fois. Citroën envoie le code au numéro de votre compte.")
                }

                Section {
                    TextField("Code reçu par SMS", text: $smsCode)
                        .textContentType(.oneTimeCode)
                        .keyboardType(.numberPad)
                    SecureField("PIN à 4 chiffres", text: $pin)
                        .keyboardType(.numberPad)
                        .onChange(of: pin) { _, value in
                            pin = String(value.filter(\.isNumber).prefix(4))
                        }
                } footer: {
                    if let message = climate.message { Text(message) }
                }

                Section {
                    Button(climate.isActivating ? "Activation…" : "Activer") {
                        Task {
                            await climate.activate(smsCode: smsCode.trimmingCharacters(in: .whitespaces), pin: pin)
                            if climate.isActivated { dismiss() }
                        }
                    }
                    .disabled(smsCode.isEmpty || pin.count != 4 || climate.isActivating)
                }

                Section {
                    Button("Réinitialiser l'activation", role: .destructive) { showsResetConfirmation = true }
                        .confirmationDialog("Réinitialiser l'activation ?", isPresented: $showsResetConfirmation,
                                            titleVisibility: .visible) {
                            Button("Réinitialiser", role: .destructive) {
                                climate.resetOTP()
                                smsCode = ""
                                pin = ""
                            }
                        } message: {
                            Text("Il faudra attendre environ 24 h avant une nouvelle activation.")
                        }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Clim à distance")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer", systemImage: "xmark") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}
