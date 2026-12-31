import SwiftUI
import WidgetKit

// MARK: - Jauge « liquide » (statique)

/// Jauge liquide figée : les widgets ne supportent pas l'animation continue.
/// Le dégradé + le reflet brillant + la surface en vague donnent l'effet liquide.
struct LiquidGauge: View {
    let level: Double
    let color: Color
    var showsTerminal = false

    var body: some View {
        VStack(spacing: 3) {
            if showsTerminal {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(Color.white.opacity(0.28))
                    .frame(width: 26, height: 7)
            }
            gauge
        }
    }

    private var gauge: some View {
        ZStack(alignment: .bottom) {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.white.opacity(0.07))
            Rectangle()
                .fill(LinearGradient(colors: [color.opacity(0.72), color],
                                     startPoint: .top, endPoint: .bottom))
                .clipShape(WaveShape(level: level))
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(LinearGradient(colors: [Color.white.opacity(0.30), Color.white.opacity(0.0)],
                                     startPoint: .top, endPoint: .bottom))
                .padding(2)
        }
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .stroke(Color.white.opacity(0.12), lineWidth: 1)
        )
    }
}

/// Surface de liquide ondulée (phase figée).
struct WaveShape: Shape {
    var level: Double

    func path(in rect: CGRect) -> Path {
        let level = min(max(level, 0), 1)
        let surfaceY = (1 - level) * rect.height
        let wavelength = rect.width / 1.4

        var path = Path()
        path.move(to: CGPoint(x: 0, y: rect.height))
        path.addLine(to: CGPoint(x: 0, y: surfaceY))
        for x in stride(from: 0.0, through: Double(rect.width), by: 0.5) {
            let y = surfaceY + sin((x / wavelength) + 1.2) * 2.2
            path.addLine(to: CGPoint(x: x, y: y))
        }
        path.addLine(to: CGPoint(x: rect.width, y: rect.height))
        path.closeSubpath()
        return path
    }
}

// MARK: - Formatage

enum WidgetFormat {
    static func km(_ value: Double?) -> String {
        guard let value else { return "—" }
        return "\(Int(value.rounded())) km"
    }
}

// MARK: - Fraîcheur des données

/// Date de la dernière remontée du véhicule. Jour et heure toujours affichés : un widget
/// reste à l'écran longtemps, « 14:32 » seul laisserait croire à des données du jour.
struct DataDateLabel: View {
    let date: Date
    var compact = false

    private var isOld: Bool { Date().timeIntervalSince(date) > 24 * 3600 }

    var body: some View {
        let value = date.formatted(.dateTime.day().month(.abbreviated).hour().minute())
        Text(compact ? value : String(localized: "Données du \(value)"))
            .font(.caption2)
            .foregroundStyle(isOld ? WidgetTheme.fuelLight : WidgetTheme.textSecondary)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .accessibilityLabel("Données du \(value)")
    }
}

// MARK: - Colonne « réservoir + libellés »

struct EnergyColumn: View {
    let title: String
    let percent: Int
    let rangeKm: Double?
    let level: Double
    let color: Color
    var showsTerminal = false

    var body: some View {
        HStack(spacing: 10) {
            LiquidGauge(level: level, color: color, showsTerminal: showsTerminal)
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(WidgetTheme.textSecondary)
                Text("\(percent) %")
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .foregroundStyle(color)
                    .monospacedDigit()
                Text(WidgetFormat.km(rangeKm))
                    .font(.caption)
                    .foregroundStyle(WidgetTheme.textSecondary)
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Barre d'autonomie combinée

struct CombinedRangeBar: View {
    let fuelFraction: Double
    let electricFraction: Double

    var body: some View {
        GeometryReader { geo in
            let width = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.08))
                HStack(spacing: 2) {
                    if fuelFraction > 0.0005 {
                        Capsule()
                            .fill(LinearGradient(colors: [WidgetTheme.fuel, WidgetTheme.fuelLight],
                                                 startPoint: .leading, endPoint: .trailing))
                            .frame(width: width * fuelFraction)
                    }
                    if electricFraction > 0.0005 {
                        Capsule().fill(WidgetTheme.electric)
                            .frame(width: width * electricFraction)
                    }
                }
            }
        }
        .frame(height: 10)
    }
}

// MARK: - Vue principale (aiguillage selon la taille)

struct VehicleWidgetView: View {
    let snapshot: WidgetSnapshot?

    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            switch family {
            case .systemMedium:
                MediumWidgetView(snapshot: snapshot)
            case .systemLarge:
                LargeWidgetView(snapshot: snapshot)
            default:
                SmallWidgetView(snapshot: snapshot)
            }
        }
        .containerBackground(for: .widget) { WidgetTheme.background }
    }
}

// MARK: - Placeholder (aucune donnée)

struct WidgetPlaceholder: View {
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: "car.fill")
                .font(.title2)
                .foregroundStyle(WidgetTheme.textSecondary)
            Text("Ouvrir l'app")
                .font(.caption)
                .foregroundStyle(WidgetTheme.textSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Petit

struct SmallWidgetView: View {
    let snapshot: WidgetSnapshot?

    var body: some View {
        if let snapshot {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: 4) {
                        Image(systemName: snapshot.isCharging ? "bolt.fill" : "battery.75")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(WidgetTheme.batteryColor(level: snapshot.socProgress))
                        Text("Batterie")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(WidgetTheme.textSecondary)
                    }
                    Spacer(minLength: 0)
                    Text("\(snapshot.socPercent) %")
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(WidgetTheme.textPrimary)
                        .monospacedDigit()
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text(WidgetFormat.km(snapshot.electricRangeKm))
                        .font(.caption)
                        .foregroundStyle(WidgetTheme.textSecondary)
                        .monospacedDigit()
                    Spacer(minLength: 0)
                    Text(snapshot.chargeStatusLabel)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(snapshot.isCharging
                                         ? WidgetTheme.batteryColor(level: snapshot.socProgress)
                                         : WidgetTheme.textSecondary)
                        .lineLimit(1)
                    if let date = snapshot.lastReportedAt {
                        DataDateLabel(date: date, compact: true)
                    }
                }
                LiquidGauge(level: snapshot.socProgress,
                            color: WidgetTheme.batteryColor(level: snapshot.socProgress),
                            showsTerminal: true)
                    .frame(width: 44)
                    .frame(maxHeight: .infinity)
            }
            .padding(14)
        } else {
            WidgetPlaceholder()
        }
    }
}

// MARK: - Moyen

struct MediumWidgetView: View {
    let snapshot: WidgetSnapshot?

    var body: some View {
        if let snapshot {
            VStack(spacing: 12) {
                HStack(spacing: 20) {
                    EnergyColumn(title: String(localized: "Batterie"),
                                 percent: snapshot.socPercent,
                                 rangeKm: snapshot.electricRangeKm,
                                 level: snapshot.socProgress,
                                 color: WidgetTheme.batteryColor(level: snapshot.socProgress),
                                 showsTerminal: true)
                    EnergyColumn(title: String(localized: "Essence"),
                                 percent: snapshot.fuelPercent,
                                 rangeKm: snapshot.fuelRangeKm,
                                 level: snapshot.fuelProgress,
                                 color: WidgetTheme.fuel)
                }
                .frame(maxHeight: .infinity)

                rangeFooter(snapshot)
            }
            .padding(14)
        } else {
            WidgetPlaceholder()
        }
    }

    private func rangeFooter(_ snapshot: WidgetSnapshot) -> some View {
        let (fuel, electric) = fractions(snapshot)
        return VStack(spacing: 6) {
            HStack {
                Text(snapshot.chargeStatusLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(WidgetTheme.textSecondary)
                Spacer()
                Text(WidgetFormat.km(snapshot.totalRangeKm))
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundStyle(WidgetTheme.textPrimary)
                    .monospacedDigit()
            }
            CombinedRangeBar(fuelFraction: fuel, electricFraction: electric)
            if let date = snapshot.lastReportedAt {
                DataDateLabel(date: date)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
    }
}

// MARK: - Grand

struct LargeWidgetView: View {
    let snapshot: WidgetSnapshot?

    var body: some View {
        if let snapshot {
            VStack(alignment: .leading, spacing: 16) {
                header(snapshot)

                HStack(spacing: 24) {
                    EnergyColumn(title: String(localized: "Batterie"),
                                 percent: snapshot.socPercent,
                                 rangeKm: snapshot.electricRangeKm,
                                 level: snapshot.socProgress,
                                 color: WidgetTheme.batteryColor(level: snapshot.socProgress),
                                 showsTerminal: true)
                    EnergyColumn(title: String(localized: "Essence"),
                                 percent: snapshot.fuelPercent,
                                 rangeKm: snapshot.fuelRangeKm,
                                 level: snapshot.fuelProgress,
                                 color: WidgetTheme.fuel)
                }
                .frame(maxHeight: .infinity)

                rangeSection(snapshot)

                if snapshot.isCharging {
                    chargingInfo(snapshot)
                }

                Spacer(minLength: 0)
            }
            .padding(18)
        } else {
            WidgetPlaceholder()
        }
    }

    private func header(_ snapshot: WidgetSnapshot) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 1) {
                Text(snapshot.vehicleName ?? String(localized: "Mon véhicule"))
                    .font(.headline)
                    .foregroundStyle(WidgetTheme.textPrimary)
                    .lineLimit(1)
                if let date = snapshot.lastReportedAt {
                    DataDateLabel(date: date)
                }
            }
            Spacer()
            statusPill(snapshot)
        }
    }

    private func statusPill(_ snapshot: WidgetSnapshot) -> some View {
        Text(snapshot.chargeStatusLabel)
            .font(.caption.weight(.semibold))
            .foregroundStyle(snapshot.isCharging ? .white : WidgetTheme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(snapshot.isCharging
                               ? Color(red: 0.15, green: 0.78, blue: 0.45)
                               : Color.white.opacity(0.10))
            )
    }

    private func rangeSection(_ snapshot: WidgetSnapshot) -> some View {
        let (fuel, electric) = fractions(snapshot)
        return VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                HStack(spacing: 6) {
                    Image(systemName: "road.lanes")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(WidgetTheme.fuel)
                    Text("Autonomie totale")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(WidgetTheme.textPrimary)
                }
                Spacer()
                Text(WidgetFormat.km(snapshot.totalRangeKm))
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .foregroundStyle(WidgetTheme.textPrimary)
                    .monospacedDigit()
            }
            CombinedRangeBar(fuelFraction: fuel, electricFraction: electric)
            HStack(spacing: 14) {
                legend(color: WidgetTheme.fuel, text: String(localized: "Essence"))
                legend(color: WidgetTheme.electric, text: String(localized: "Électrique"))
            }
        }
    }

    private func chargingInfo(_ snapshot: WidgetSnapshot) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "bolt.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color(red: 0.35, green: 0.92, blue: 0.60))
            if let end = snapshot.chargeEndDate, end > Date() {
                Text("Fin prévue à \(end.formatted(date: .omitted, time: .shortened))")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(WidgetTheme.textPrimary)
                    .monospacedDigit()
            }
            if let rate = snapshot.chargingRateKmH, rate > 0 {
                Text("· +\(rate) km/h")
                    .font(.caption)
                    .foregroundStyle(WidgetTheme.textSecondary)
                    .monospacedDigit()
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(red: 0.15, green: 0.78, blue: 0.45).opacity(0.14))
        )
    }

    private func legend(color: Color, text: String) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(text)
                .font(.caption2)
                .foregroundStyle(WidgetTheme.textSecondary)
        }
    }
}

// MARK: - Helpers partagés

private func fractions(_ snapshot: WidgetSnapshot) -> (fuel: Double, electric: Double) {
    let total = snapshot.totalRangeKm ?? ((snapshot.fuelRangeKm ?? 0) + (snapshot.electricRangeKm ?? 0))
    guard total > 0 else { return (0, 0) }
    let fuel = min(max((snapshot.fuelRangeKm ?? 0) / total, 0), 1)
    let electric = min(max((snapshot.electricRangeKm ?? 0) / total, 0), 1)
    return (fuel, electric)
}
