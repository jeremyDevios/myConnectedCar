import SwiftUI

/// Petite cellule de tableau de bord : pastille, valeur, libellé et jauge facultative.
struct InfoTile: Identifiable {
    let icon: String
    let title: LocalizedStringResource
    let value: String
    var caption: String? = nil
    var tint: Color = Theme.textPrimary
    var progress: Double? = nil
    var id: String { "\(title.key)" }
}

/// Grille à deux colonnes (une seule en très grands caractères), lignes de même hauteur.
struct TileGrid: View {
    let tiles: [InfoTile]
    @SwiftUI.Environment(\.dynamicTypeSize) private var typeSize: DynamicTypeSize

    var body: some View {
        let columns = typeSize.isAccessibilitySize ? 1 : 2
        VStack(spacing: 10) {
            ForEach(Array(stride(from: 0, to: tiles.count, by: columns)), id: \.self) { start in
                HStack(spacing: 10) {
                    ForEach(tiles[start..<min(start + columns, tiles.count)]) { InfoTileView(tile: $0) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct InfoTileView: View {
    let tile: InfoTile

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: tile.icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(tile.tint)
                    .frame(width: 32, height: 32)
                    .background(tile.tint.opacity(0.14), in: .circle)
                    .accessibilityHidden(true)
                Text(tile.title)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(2)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(tile.value)
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                if let caption = tile.caption {
                    Text(caption)
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            Spacer(minLength: 0)
            if let progress = tile.progress {
                Capsule()
                    .fill(Theme.track)
                    .frame(height: 4)
                    .overlay(alignment: .leading) {
                        GeometryReader { geometry in
                            Capsule()
                                .fill(tile.tint)
                                .frame(width: geometry.size.width * min(max(progress, 0), 1))
                        }
                    }
                    .accessibilityHidden(true)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.surface, in: .rect(cornerRadius: Radius.control, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Section titrée d'une grille de cellules.
struct TileSection: View {
    let title: LocalizedStringKey
    let tiles: [InfoTile]

    var body: some View {
        if !tiles.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title)
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                TileGrid(tiles: tiles)
            }
        }
    }
}
