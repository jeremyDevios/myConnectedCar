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
        completion(VehicleEntry(date: Date(), snapshot: WidgetSnapshotStore.read()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<VehicleEntry>) -> Void) {
        let snapshot = WidgetSnapshotStore.read()
        let entry = VehicleEntry(date: Date(), snapshot: snapshot)

        // Rafraîchissement : plus fréquent pendant une charge (15 min) qu'au repos (30 min).
        let minutes = snapshot?.isCharging == true ? 15 : 30
        let next = Calendar.current.date(byAdding: .minute, value: minutes, to: Date())
            ?? Date().addingTimeInterval(30 * 60)
        completion(Timeline(entries: [entry], policy: .after(next)))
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
