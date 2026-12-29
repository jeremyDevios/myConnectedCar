import SwiftUI

/// En-tête : nom, état et fraîcheur des données, puis le véhicule posé sur un halo discret.
struct VehicleHeroView: View {
    let name: String?
    let status: String?
    let reportedAt: Date?
    let imageURL: URL?
    let modelURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name ?? String(localized: "Mon véhicule"))
                .font(.title.weight(.semibold))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)

            // Réévalué chaque minute : « il y a 3 min » ne doit pas se figer.
            TimelineView(.everyMinute) { _ in
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textSecondary)
            }

            car
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var subtitle: String {
        let freshness = reportedAt.map { String(localized: "Données : \(Formatting.relativeTime($0))") }
        return [status, freshness].compactMap { $0 }.joined(separator: " · ")
    }

    private var car: some View {
        ZStack {
            Ellipse()
                .fill(Theme.textPrimary.opacity(0.10))
                .frame(width: 280, height: 46)
                .blur(radius: 26)
                .offset(y: 66)
            carContent
        }
        .frame(maxWidth: .infinity)
        .frame(height: 190)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var carContent: some View {
        if let modelURL {
            CarModelView(modelURL: modelURL, imageURL: imageURL)
        } else if let imageURL {
            AsyncImage(url: imageURL, transaction: Transaction(animation: .easeOut(duration: 0.4))) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFit().transition(.opacity)
                case .failure:
                    placeholder
                default:
                    Color.clear
                }
            }
        } else {
            placeholder
        }
    }

    private var placeholder: some View {
        Image(systemName: "car.side.fill")
            .font(.system(size: 110, weight: .ultraLight))
            .foregroundStyle(Theme.textPrimary.opacity(0.35))
    }
}

#Preview {
    VehicleHeroView(name: "Citroën C5 Aircross Hybrid", status: "Verrouillé", reportedAt: Date(),
                    imageURL: nil, modelURL: nil)
        .padding()
        .preferredColorScheme(.dark)
}
