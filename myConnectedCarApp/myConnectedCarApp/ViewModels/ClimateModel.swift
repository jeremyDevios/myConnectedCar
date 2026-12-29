import Foundation
import Observation

/// État de la commande de clim / préconditionnement à distance.
@MainActor
@Observable
final class ClimateModel {
    private(set) var isActive: Bool
    private(set) var isSending = false
    private(set) var isRequestingSMS = false
    private(set) var isActivating = false
    var message: String?

    private var isDemoActivated = false
    var isActivated: Bool { DemoMode.isEnabled ? isDemoActivated : InWeboOTP.shared.isActivated }

    /// Journal brut des échanges InWebo (débug).
    var debugLog: String { InWeboOTP.shared.debugLog }

    func clearDebug() { InWeboOTP.shared.clearDebugLog() }

    func resetOTP() {
        InWeboOTP.shared.reset()
        message = "État OTP réinitialisé. Attendez ~24 h avant de réactiver."
    }

    init(isActive: Bool?) {
        self.isActive = isActive ?? false
    }

    func update(isActive: Bool?) {
        self.isActive = isActive ?? false
    }

    /// Demande l'envoi du code SMS d'activation OTP.
    func requestSMS() async {
        isRequestingSMS = true
        defer { isRequestingSMS = false }
        do {
            if !DemoMode.isEnabled { try await StellantisClient.shared.requestSMSCode() }
            message = "SMS envoyé. Saisissez le code reçu et choisissez un PIN."
        } catch {
            message = error.userMessage
        }
    }

    /// Active l'OTP InWebo (une seule fois).
    func activate(smsCode: String, pin: String) async {
        guard !isActivating else { return }
        isActivating = true
        defer { isActivating = false }
        do {
            if DemoMode.isEnabled {
                isDemoActivated = true
            } else {
                try await InWeboOTP.shared.activate(smsCode: smsCode, pin: pin)
            }
            message = String(localized: "Activation réussie. Vous pouvez lancer la climatisation.")
        } catch {
            message = error.userMessage
        }
    }

    /// Bascule le préconditionnement : OTP → token remote → MQTT.
    func toggle(vin: String?, customerID: String?) async {
        guard !isSending else { return }
        isSending = true
        defer { isSending = false }
        message = nil
        if DemoMode.isEnabled { // Aucune commande réelle en démo.
            try? await Task.sleep(for: .seconds(1))
            message = String(localized: "Démo : aucune commande envoyée.")
            return
        }
        guard let vin, let customerID, !vin.isEmpty, !customerID.isEmpty else {
            message = String(localized: "Informations du véhicule indisponibles. Synchronisez puis réessayez.")
            return
        }
        do {
            let otp = try await InWeboOTP.shared.generateCode()
            let remoteToken = try await RemoteCommandClient.shared.remoteAccessToken(otpCode: otp)
            try await RemoteCommandClient.shared.precondition(vin: vin, customerID: customerID,
                                                              remoteToken: remoteToken, activate: !isActive)
            message = isActive
                ? String(localized: "Demande d'arrêt envoyée au véhicule.")
                : String(localized: "Demande de climatisation envoyée au véhicule.")
        } catch {
            message = error.userMessage
        }
    }
}
