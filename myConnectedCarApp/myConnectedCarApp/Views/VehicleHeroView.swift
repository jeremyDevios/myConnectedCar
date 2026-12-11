import SwiftUI

/// En-tête du dashboard : marque → modèle → véhicule.
/// La voiture (photo API, ou modèle 3D si `modelURL` est renseigné) est posée
/// sur un halo orangé et un cercle au sol.
struct VehicleHeroView: View {
    let brand: String?
    let modelName: String?
    let imageURL: URL?
    let modelURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Marque puis modèle
            VStack(alignment: .leading, spacing: 2) {
                Text(brand?.uppercased() ?? "—")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.fuel)
                    .kerning(1.2)
                Text(modelName ?? " ")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }

            car
        }
    }

    // MARK: - Véhicule

    private var car: some View {
        ZStack {
            // Halo orangé (ombre / lueur)
            Ellipse()
                .fill(Theme.fuel.opacity(0.22))
                .blur(radius: 32)
                .frame(width: 260, height: 100)
                .offset(y: 30)

            // Voiture : 3D si disponible, sinon photo API.
            carContent
        }
        .frame(maxWidth: .infinity)
        .frame(height: 150)
    }

    @ViewBuilder
    private var carContent: some View {
        if let modelURL {
            CarModelView(modelURL: modelURL, imageURL: imageURL)
        } else if let imageURL {
            AsyncImage(url: imageURL) { phase in
                if case .success(let image) = phase {
                    image
                        .resizable()
                        .scaledToFit()
                        .shadow(color: Theme.fuel.opacity(0.35), radius: 18, x: 0, y: 6)
                } else {
                    placeholder
                }
            }
            .frame(height: 135)
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        Image(systemName: "car.side.fill")
            .font(.system(size: 96, weight: .ultraLight))
            .foregroundStyle(Theme.textSecondary.opacity(0.55))
    }
}
