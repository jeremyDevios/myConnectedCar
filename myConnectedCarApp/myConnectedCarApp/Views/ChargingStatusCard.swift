import SwiftUI

/// Carte d'état de charge. Pilotée par `status` (l'état réel), pas par
/// `chargingMode` qui peut rester « Slow » même hors charge.
struct ChargingStatusCard: View {
    let status: ChargingStatus?
    let isPlugged: Bool?
    let remainingSeconds: TimeInterval?
    /// Fin estimée d'après l'heure de remontée du véhicule, si elle est connue.
    let endDate: Date?
    let rate: Int?
    let mode: String?

    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool

    private var isCharging: Bool { status == .inProgress }

    var body: some View {
        // Le temps restant avance même sans nouvelle synchronisation.
        TimelineView(.everyMinute) { context in
            card(now: context.date)
        }
    }

    private func card(now: Date) -> some View {
        GlassCard {
            HStack(spacing: 14) {
                Image(systemName: iconName)
                    .font(.system(size: 22))
                    .foregroundStyle(iconTint)
                    .symbolEffect(.variableColor.iterative.reversing,
                                  options: .repeating,
                                  isActive: isCharging && !reduceMotion)
                    .frame(width: 28)

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                    if let subtitle = subtitle(now: now) {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }

                Spacer()

                if let remaining = remaining(now: now) {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(Formatting.duration(remaining))
                            .font(.headline)
                            .monospacedDigit()
                        if let endDate {
                            Text("fin vers \(endDate.formatted(date: .omitted, time: .shortened))")
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
            }
        }
    }

    private var title: String {
        switch status {
        case .inProgress: return String(localized: "En charge")
        case .finished: return String(localized: "Charge terminée")
        case .stopped: return String(localized: "Charge en pause")
        case .failure: return String(localized: "Erreur de charge")
        case .disconnected, .unknown:
            return isPlugged == true ? String(localized: "Branché") : String(localized: "Débranché")
        case nil: return isPlugged == true ? String(localized: "Branché") : String(localized: "Sans charge")
        }
    }

    private func remaining(now: Date) -> TimeInterval? {
        guard isCharging else { return nil }
        let value = endDate.map { $0.timeIntervalSince(now) } ?? remainingSeconds
        guard let value, value >= 60 else { return nil }
        return value
    }

    private func subtitle(now: Date) -> String? {
        guard isCharging else { return nil }
        if let endDate, endDate <= now {
            return String(localized: "Fin prévue à \(endDate.formatted(date: .omitted, time: .shortened)), en attente de nouvelles données")
        }
        var parts: [String] = []
        if let mode, mode != "No", !mode.isEmpty {
            parts.append(mode == "Quick" ? String(localized: "Rapide") : String(localized: "Lente"))
        }
        if let rate, rate > 0 {
            parts.append("+\(rate) km/h")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private var iconName: String {
        switch status {
        case .inProgress: return "bolt.fill"
        case .finished: return "checkmark.circle.fill"
        case .stopped: return "pause.circle.fill"
        case .failure: return "exclamationmark.triangle.fill"
        default: return "powerplug.fill"
        }
    }

    private var iconTint: Color {
        switch status {
        case .failure: return Theme.batteryRed
        case .inProgress, .finished: return Theme.batteryGreen
        default: return Theme.textSecondary
        }
    }
}
