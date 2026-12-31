import Foundation
import Observation

/// Ce que le véhicule a remonté au sujet de la climatisation.
struct ClimateReport: Equatable {
    var isActive: Bool?
    var reportedAt: Date?
}

/// État de la commande de clim / préconditionnement à distance.
@MainActor
@Observable
final class ClimateModel {
    /// Envoie la commande : VIN, identifiant client, programmes du véhicule, marche ou arrêt.
    typealias Send = (String, String, [PreconditioningProgram]?, Bool) async throws -> Void

    private(set) var isSending = false
    private(set) var isRequestingSMS = false
    private(set) var isActivating = false
    var message: String?

    /// État remonté par le véhicule.
    private(set) var reportedActive: Bool
    /// État demandé, tant que le véhicule ne l'a pas confirmé.
    private(set) var pendingTarget: Bool?
    private var sentAt: Date?
    private var confirmationTask: Task<Void, Never>?

    var isActive: Bool { pendingTarget ?? reportedActive }
    var isAwaitingConfirmation: Bool { pendingTarget != nil }

    private let send: Send
    private let confirmationDelays: [Duration]
    /// En démo, aucune commande n'est envoyée.
    private let isDemo: Bool
    /// Écart toléré entre l'horloge du véhicule et celle de l'iPhone.
    private static let clockTolerance: TimeInterval = 30

    private var isDemoActivated = false
    var isActivated: Bool { isDemo ? isDemoActivated : InWeboOTP.shared.isActivated }

    /// Journal brut des échanges InWebo (débug).
    var debugLog: String { InWeboOTP.shared.debugLog }

    func clearDebug() { InWeboOTP.shared.clearDebugLog() }

    func resetOTP() {
        InWeboOTP.shared.reset()
        message = String(localized: "État OTP réinitialisé. Attendez ~24 h avant de réactiver.")
    }

    init(isActive: Bool?,
         send: @escaping Send = ClimateModel.sendCommand,
         confirmationDelays: [Duration] = [.seconds(15), .seconds(30), .seconds(60), .seconds(60)],
         isDemo: Bool? = nil) {
        reportedActive = isActive ?? false
        self.send = send
        self.confirmationDelays = confirmationDelays
        self.isDemo = isDemo ?? DemoMode.isEnabled
    }

    func update(_ report: ClimateReport) {
        reportedActive = report.isActive ?? false
        confirmIfReached(report)
    }

    /// Demande l'envoi du code SMS d'activation OTP.
    func requestSMS() async {
        isRequestingSMS = true
        defer { isRequestingSMS = false }
        do {
            if !isDemo { try await StellantisClient.shared.requestSMSCode() }
            message = String(localized: "SMS envoyé. Saisissez le code reçu et choisissez un PIN.")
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
            if isDemo {
                isDemoActivated = true
            } else {
                try await InWeboOTP.shared.activate(smsCode: smsCode, pin: pin)
            }
            message = String(localized: "Activation réussie. Vous pouvez lancer la climatisation.")
        } catch {
            message = error.userMessage
        }
    }

    /// Bascule le préconditionnement, puis relit l'état du véhicule jusqu'à confirmation.
    /// - Parameter refresh: relit le statut du véhicule.
    func toggle(vin: String?, customerID: String?, programs: [PreconditioningProgram]?,
                refresh: @escaping () async -> ClimateReport) async {
        guard !isSending else { return }
        isSending = true
        defer { isSending = false }
        message = nil
        if isDemo { // Aucune commande réelle en démo.
            try? await Task.sleep(for: .seconds(1))
            message = String(localized: "Démo : aucune commande envoyée.")
            return
        }
        guard let vin, let customerID, !vin.isEmpty, !customerID.isEmpty else {
            message = String(localized: "Informations du véhicule indisponibles. Synchronisez puis réessayez.")
            return
        }
        let target = !isActive
        let start = Date()
        do {
            try await send(vin, customerID, programs, target)
        } catch {
            message = error.userMessage
            return
        }
        message = target
            ? String(localized: "Demande de climatisation envoyée au véhicule.")
            : String(localized: "Demande d'arrêt envoyée au véhicule.")
        awaitConfirmation(of: target, sentAt: start, refresh: refresh)
    }

    /// Attend la fin de la vérification en cours (tests).
    func waitForConfirmation() async {
        await confirmationTask?.value
    }

    private func awaitConfirmation(of target: Bool, sentAt: Date,
                                   refresh: @escaping () async -> ClimateReport) {
        confirmationTask?.cancel()
        pendingTarget = target
        self.sentAt = sentAt
        confirmationTask = Task { [weak self, confirmationDelays] in
            for delay in confirmationDelays {
                do { try await Task.sleep(for: delay) } catch { return }
                let report = await refresh()
                guard !Task.isCancelled, let self else { return }
                self.update(report)
                if !self.isAwaitingConfirmation { return }
            }
            guard !Task.isCancelled, let self else { return }
            self.pendingTarget = nil
            self.message = String(localized: "Le véhicule n'a pas confirmé la commande. Vérifiez dans quelques minutes.")
        }
    }

    /// Seule une remontée postérieure à l'envoi peut confirmer la commande.
    private func confirmIfReached(_ report: ClimateReport) {
        guard let target = pendingTarget, let sentAt, let reportedAt = report.reportedAt,
              reportedAt > sentAt.addingTimeInterval(-Self.clockTolerance),
              reportedActive == target else { return }
        pendingTarget = nil
        confirmationTask?.cancel()
        message = target
            ? String(localized: "La climatisation est en marche.")
            : String(localized: "La climatisation est arrêtée.")
    }

    private static func sendCommand(vin: String, customerID: String,
                                    programs: [PreconditioningProgram]?, activate: Bool) async throws {
        // Vérifié avant tout envoi : un format inconnu ne doit pas consommer d'OTP.
        let command: [String: ThermalProgram]
        do {
            command = try ThermalPrograms.command(from: programs)
        } catch {
            let keys = (programs ?? []).map { $0.receivedKeys.joined(separator: ",") }
            NetworkDebugLog.shared.record("PRECONDITIONING unknown program format, keys: \(keys)")
            throw error
        }
        try await RemoteCommandClient.shared.precondition(vin: vin, customerID: customerID,
                                                          activate: activate, programs: command)
    }
}
