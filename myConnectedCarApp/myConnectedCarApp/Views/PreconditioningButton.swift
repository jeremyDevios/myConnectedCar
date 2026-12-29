import SwiftUI

/// Commande de climatisation à distance.
struct PreconditioningButton: View {
    let isActive: Bool
    let isSending: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if isSending {
                    ProgressView()
                } else {
                    Image(systemName: isActive ? "fan.fill" : "fan")
                }
                Text(title)
            }
            .font(.headline)
            .foregroundStyle(Theme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 56)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.tint(isActive ? Theme.cool.opacity(0.35) : nil).interactive(),
                     in: .rect(cornerRadius: Radius.control))
        .disabled(isSending)
        .animation(.snappy, value: isActive)
    }

    private var title: LocalizedStringKey {
        if isSending { return "Envoi de la commande…" }
        return isActive ? "Arrêter la climatisation" : "Lancer la climatisation"
    }
}

#Preview {
    VStack {
        PreconditioningButton(isActive: false, isSending: false) {}
        PreconditioningButton(isActive: true, isSending: false) {}
    }
    .padding()
    .preferredColorScheme(.dark)
}
