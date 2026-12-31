import SwiftUI

/// Clés des réglages de prix (`UserDefaults` : ce ne sont pas des données sensibles).
enum PriceKeys {
    static let fuel = "price.fuel"
    static let electricity = "price.electricity"
    static let reference = "price.referenceFuel"
    static let unset = -1.0
}

/// Saisie du prix du litre et du kWh.
struct PriceSettingsView: View {
    @SwiftUI.Environment(\.dismiss) private var dismiss: DismissAction

    @AppStorage(PriceKeys.fuel) private var fuel = PriceKeys.unset
    @AppStorage(PriceKeys.electricity) private var electricity = PriceKeys.unset
    @AppStorage(PriceKeys.reference) private var reference = PriceKeys.unset

    @State private var fuelText = ""
    @State private var electricityText = ""
    @State private var referenceText = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    field("Essence", text: $fuelText, unit: "€/L", prompt: "1,75")
                    field("Électricité", text: $electricityText, unit: "€/kWh", prompt: "0,20")
                } footer: {
                    Text("Indiquez 0 pour l'électricité si vous rechargez gratuitement. Le véhicule ne mesure pas les pertes à la recharge : pour les inclure, majorez le prix d'environ 15 %.")
                }

                Section {
                    field("Sans électrique", text: $referenceText, unit: "L/100 km", prompt: String(localized: "Auto"))
                } header: {
                    Text("Calcul de l'économie")
                } footer: {
                    Text("Consommation que la voiture aurait eue sur les kilomètres roulés en électrique. Laissez vide pour l'estimer à partir de vos trajets.")
                }

                if !isValid {
                    Text("Saisissez des nombres positifs, par exemple 1,75.")
                        .foregroundStyle(Theme.batteryAmber)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Prix de l'énergie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        fuel = parse(fuelText) ?? PriceKeys.unset
                        electricity = parse(electricityText) ?? PriceKeys.unset
                        reference = parse(referenceText) ?? PriceKeys.unset
                        dismiss()
                    }
                    .disabled(!isValid)
                }
            }
            .onAppear {
                fuelText = text(fuel)
                electricityText = text(electricity)
                referenceText = text(reference)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func field(_ title: LocalizedStringKey, text: Binding<String>, unit: String,
                       prompt: String) -> some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                TextField(prompt, text: text)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .accessibilityLabel(title)
                Text(unit).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    /// Vide = non saisi ; sinon un nombre entre 0 et 100, virgule ou point.
    private func parse(_ text: String) -> Double? {
        guard let value = Double(text.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")),
              (0...100).contains(value) else { return nil }
        return value
    }

    private var isValid: Bool {
        [fuelText, electricityText, referenceText].allSatisfy {
            $0.trimmingCharacters(in: .whitespaces).isEmpty || parse($0) != nil
        }
    }

    private func text(_ value: Double) -> String {
        value < 0 ? "" : value.formatted(.number.precision(.fractionLength(0...3)))
    }
}
