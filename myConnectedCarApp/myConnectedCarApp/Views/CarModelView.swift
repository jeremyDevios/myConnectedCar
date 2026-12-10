import SwiftUI
import RealityKit

/// Charge un modèle 3D `.usdz` depuis une URL distante et l'affiche en rotation.
/// Utilisé uniquement quand `AppConfig.carModelURL` est renseigné ; sinon l'image
/// officielle du véhicule est affichée en arrière-plan de l'anneau.
struct CarModelView: View {
    let modelURL: URL?
    let imageURL: URL?

    @State private var model: Entity?

    var body: some View {
        Group {
            if let model {
                RealityView { content in
                    content.add(model)
                }
            } else if let imageURL {
                AsyncImage(url: imageURL) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFit()
                    case .failure:
                        placeholder
                    case .empty:
                        ProgressView()
                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 240)
        .task(id: modelURL) {
            guard let modelURL else { return }
            // TODO: ajuster échelle/orientation/caméra selon le modèle hébergé.
            model = try? await ModelEntity(contentsOf: modelURL)
        }
    }

    private var placeholder: some View {
        Image(systemName: "car.fill")
            .font(.system(size: 52))
            .foregroundStyle(Theme.textSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
