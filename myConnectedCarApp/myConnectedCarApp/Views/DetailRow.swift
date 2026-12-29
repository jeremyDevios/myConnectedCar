import SwiftUI

/// Ligne « libellé … valeur » d'une section groupée.
struct DetailRow: View {
    let title: LocalizedStringKey
    let value: String
    var tint: Color = Theme.textPrimary

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                label
                Spacer(minLength: 0)
                detail
            }
            VStack(alignment: .leading, spacing: 2) {
                label
                detail
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 13)
        .accessibilityElement(children: .combine)
    }

    private var label: some View {
        Text(title).foregroundStyle(Theme.textSecondary)
    }

    private var detail: some View {
        Text(value).fontWeight(.medium).monospacedDigit().foregroundStyle(tint)
    }
}

/// Section titrée dont les lignes sont séparées par un filet.
struct DetailSection<Content: View>: View {
    let title: LocalizedStringKey
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        row
                        if row.id != rows.last?.id { Divider().overlay(Theme.track) }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 4)
            .background(Theme.surface, in: .rect(cornerRadius: Radius.card, style: .continuous))
        }
    }
}

#Preview {
    DetailSection(title: "Véhicule") {
        DetailRow(title: "Kilométrage", value: "81 367 km")
        DetailRow(title: "Alertes", value: "2", tint: Theme.batteryRed)
    }
    .padding()
    .preferredColorScheme(.dark)
}
