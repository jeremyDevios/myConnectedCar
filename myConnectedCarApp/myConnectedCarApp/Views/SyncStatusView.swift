import SwiftUI

struct SyncStatusView: View {
    let state: DashboardSyncState
    let lastAttempt: Date?
    let reportedAt: Date?
    let warnings: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(tint)
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(tint)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if state == .loading {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            if let reportedAt {
                Text("Données véhicule : \(Formatting.relativeTime(reportedAt))")
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
            }

            if !warnings.isEmpty {
                Text(warnings.joined(separator: "\n"))
                    .font(.caption2)
                    .foregroundStyle(Theme.batteryAmber)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var icon: String {
        switch state {
        case .idle: return "arrow.trianglehead.2.clockwise"
        case .loading: return "arrow.trianglehead.2.clockwise.rotate.90"
        case .success: return "checkmark.circle.fill"
        case .failure: return "exclamationmark.triangle.fill"
        }
    }

    private var tint: Color {
        switch state {
        case .idle: return Theme.textSecondary
        case .loading: return Theme.electric
        case .success: return Theme.batteryGreen
        case .failure: return Theme.batteryRed
        }
    }

    private var message: String {
        switch state {
        case .idle:
            return lastAttempt.map { "Dernière tentative \(Formatting.relativeTime($0))" } ?? "Pas encore synchronisé"
        case .loading:
            return "Synchronisation en cours…"
        case .success(let date):
            return "Synchronisation réussie \(Formatting.relativeTime(date))"
        case .failure(let message):
            return "Échec de la synchronisation : \(message)"
        }
    }
}

#Preview("Failure") {
    SyncStatusView(
        state: .failure("Erreur HTTP 401"),
        lastAttempt: Date(),
        reportedAt: Date().addingTimeInterval(-13 * 86_400),
        warnings: ["Trajets : Erreur HTTP 503"]
    )
    .padding()
    .preferredColorScheme(.dark)
}

#Preview("Success") {
    SyncStatusView(
        state: .success(Date()),
        lastAttempt: Date(),
        reportedAt: Date(),
        warnings: []
    )
    .padding()
    .preferredColorScheme(.dark)
}
