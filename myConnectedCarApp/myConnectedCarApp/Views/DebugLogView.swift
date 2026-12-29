import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// Collapsible diagnostic log with copy and clear actions.
struct DebugLogView: View {
    let title: LocalizedStringResource
    let log: String
    var onClear: (() -> Void)?

    init(
        _ title: LocalizedStringResource = "Journal réseau",
        log: String,
        onClear: (() -> Void)? = nil
    ) {
        self.title = title
        self.log = log
        self.onClear = onClear
    }

    var body: some View {
        if !log.isEmpty {
            DisclosureGroup {
                VStack(alignment: .leading, spacing: 8) {
                    ScrollView {
                        Text(verbatim: log)
                            .font(.caption.monospaced())
                            .foregroundStyle(Theme.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .textSelection(.enabled)
                    }
                    .frame(maxHeight: 260)

                    HStack(spacing: 16) {
                        Button {
                            #if canImport(UIKit)
                            UIPasteboard.general.string = log
                            #endif
                        } label: {
                            Label("Copier", systemImage: "doc.on.doc")
                        }
                        if let onClear {
                            Button(role: .destructive, action: onClear) {
                                Label("Effacer", systemImage: "trash")
                            }
                        }
                    }
                    .font(.caption)
                }
            } label: {
                Label(title, systemImage: "ladybug")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
            }
            .accessibilityHint("Ouvre le journal de diagnostic")
        }
    }
}

#Preview {
    DebugLogView(log: "12:00:00 GET /user/vehicles → 200")
        .padding()
        .preferredColorScheme(.dark)
}
