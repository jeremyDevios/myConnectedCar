import Foundation
import Observation

/// État de la commande de clim / préconditionnement à distance.
@MainActor
@Observable
final class ClimateModel {
    private(set) var isActive: Bool
    private(set) var isSending = false
    private(set) var isRequestingSMS = false
    var message: String?

    var isActivated: Bool { InWeboOTP.shared.isActivated }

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
            try await StellantisClient.shared.requestSMSCode()
            message = "SMS envoyé. Saisissez le code reçu et choisissez un PIN."
        } catch {
            message = error.localizedDescription
        }
    }

    /// Active l'OTP InWebo (une seule fois).
    func activate(smsCode: String, pin: String) async {
        do {
            try await InWeboOTP.shared.activate(smsCode: smsCode, pin: pin)
            message = "OTP activé, vous pouvez déclencher la clim."
        } catch {
            message = error.localizedDescription
        }
    }

    /// Bascule le préconditionnement : OTP → token remote → MQTT.
    func toggle(vin: String?, customerID: String?) async {
        guard !isSending else { return }
        isSending = true
        defer { isSending = false }
        guard let vin, let customerID, !vin.isEmpty, !customerID.isEmpty else {
            message = "Données véhicule manquantes (vin / customer_id)."
            return
        }
        do {
            let otp = try await InWeboOTP.shared.generateCode()
            let remoteToken = try await RemoteCommandClient.shared.remoteAccessToken(otpCode: otp)
            try await RemoteCommandClient.shared.precondition(vin: vin, customerID: customerID,
                                                              remoteToken: remoteToken, activate: !isActive)
            message = isActive ? "Arrêt de la clim demandé." : "Clim déclenchée."
        } catch {
            message = error.localizedDescription
        }
    }
}
