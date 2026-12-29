import SwiftUI

/// Rayons partagés : cartes et contrôles.
enum Radius {
    static let card: CGFloat = 26
    static let control: CGFloat = 18
}

/// Surface de contenu, volontairement discrète. Le Liquid Glass est réservé aux
/// éléments interactifs et flottants (boutons, bandeau de synchronisation).
struct GlassCard<Content: View>: View {
    var cornerRadius: CGFloat = Radius.card
    var padding: CGFloat = 20
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: .rect(cornerRadius: cornerRadius, style: .continuous))
    }
}

/// Retour tactile visuel des surfaces pressables.
struct PressableStyle: ButtonStyle {
    @SwiftUI.Environment(\.accessibilityReduceMotion) private var reduceMotion: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.975 : 1)
            .opacity(configuration.isPressed ? 0.8 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.2), value: configuration.isPressed)
    }
}
