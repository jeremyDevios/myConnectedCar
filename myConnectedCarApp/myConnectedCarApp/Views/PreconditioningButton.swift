import SwiftUI

/// Bouton de clim à distance : dégradé rouge si actif, blanc translucide sinon.
struct PreconditioningButton: View {
    let isActive: Bool
    let isSending: Bool
    let action: () -> Void

    var body: some View {
        Button {
            action()
        } label: {
            HStack(spacing: 10) {
                if isSending {
                    ProgressView().tint(isActive ? .white : .black)
                } else {
                    Image(systemName: isActive ? "snowflake" : "fan")
                        .font(.system(size: 18, weight: .semibold))
                }
                Text(isActive ? "Climatisation en cours" : "Déclencher la clim")
                    .fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
            .foregroundStyle(isActive ? .white : .primary)
            .background {
                if isActive {
                    LinearGradient(
                        colors: [Theme.batteryRed, Theme.batteryRed.opacity(0.65)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                } else {
                    LinearGradient(
                        colors: [Color.white.opacity(0.28), Color.white.opacity(0.10)],
                        startPoint: .topLeading, endPoint: .bottomTrailing
                    )
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(isSending)
        .animation(.snappy, value: isActive)
    }
}
