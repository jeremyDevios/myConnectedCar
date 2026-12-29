import SwiftUI

/// Carte d'état de charge. Pilotée par `status` (l'état réel), pas par
/// `chargingMode` qui peut rester « Slow » même hors charge.
struct ChargingStatusCard: View {
    let status: ChargingStatus?
    let isPlugged: Bool?
    let remainingSeconds: TimeInterval?
    let rate: Int?
    let mode: String?

    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool

    private var isCharging: Bool { status == .inProgress }

    var body: some View {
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
                    if let subtitle {
                        Text(subtitle)
                            .font(.subheadline)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }

                Spacer()

                if isCharging, let remainingSeconds, remainingSeconds > 0 {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(Formatting.duration(remainingSeconds))
                            .font(.headline)
                            .monospacedDigit()
                        Text("fin vers \(Date().addingTimeInterval(remainingSeconds).formatted(date: .omitted, time: .shortened))")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }
        }
    }

    private var title: String {
        switch status {
        case .inProgress: return "En charge"
        case .finished: return "Charge terminée"
        case .stopped: return "Charge en pause"
        case .failure: return "Erreur de charge"
        case .disconnected, .unknown: return isPlugged == true ? "Branché" : "Débranché"
        case nil: return isPlugged == true ? "Branché" : "Sans charge"
        }
    }

    private var subtitle: String? {
        guard isCharging else { return nil }
        var parts: [String] = []
        if let mode, mode != "No", !mode.isEmpty {
            parts.append(mode == "Quick" ? "Rapide" : "Lente")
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
