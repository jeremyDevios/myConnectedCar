import WidgetKit
import SwiftUI

/// Entrée de la timeline : l'instantané des données véhicule.
struct VehicleEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot?
}

/// Fournit la timeline en lisant l'instantané partagé (App Group).
struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> VehicleEntry {
        VehicleEntry(date: Date(), snapshot: .preview)
    }

    func getSnapshot(in context: Context, completion: @escaping (VehicleEntry) -> Void) {
        let now = Date()
        completion(VehicleEntry(date: now, snapshot: WidgetSnapshotStore.read()?.displayed(at: now)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<VehicleEntry>) -> Void) {
        let snapshot = WidgetSnapshotStore.read()
        let now = Date()
        var entries = [VehicleEntry(date: now, snapshot: snapshot?.displayed(at: now))]
        // Une seconde entrée bascule l'affichage à l'heure de fin de charge prévue.
        if let snapshot, snapshot.isCharging, let end = snapshot.chargeEndDate, end > now {
            entries.append(VehicleEntry(date: end, snapshot: snapshot.displayed(at: end)))
        }

        // Rafraîchissement : plus fréquent pendant une charge (15 min) qu'au repos (30 min).
        let minutes = snapshot?.isCharging == true ? 15 : 30
        let next = Calendar.current.date(byAdding: .minute, value: minutes, to: Date())
            ?? Date().addingTimeInterval(30 * 60)
        completion(Timeline(entries: entries, policy: .after(next)))
    }
}

struct VehicleStatusWidget: Widget {
    let kind = "VehicleStatusWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            VehicleWidgetView(snapshot: entry.snapshot)
        }
        .configurationDisplayName("myCar")
        .description("Batterie, essence, charge et autonomie.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct MyConnectedCarWidgetBundle: WidgetBundle {
    var body: some Widget {
        VehicleStatusWidget()
    }
}
