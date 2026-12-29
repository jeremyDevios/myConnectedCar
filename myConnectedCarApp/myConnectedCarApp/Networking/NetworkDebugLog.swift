import Foundation
import Observation

/// In-memory network diagnostics. Headers, query items and successful response
/// bodies are excluded. Error bodies are redacted and truncated before logging.
@MainActor
@Observable
final class NetworkDebugLog {
    static let shared = NetworkDebugLog()

    private(set) var text = ""

    private init() {}

    func record(_ message: String) {
        let time = Date().formatted(date: .omitted, time: .standard)
        text.append("\(time) \(message)\n")

        let maximumLength = 30_000
        if text.count > maximumLength {
            text = String(text.suffix(maximumLength / 2))
        }
    }

    func clear() {
        text = ""
    }

    static func endpoint(_ url: URL) -> String {
        url.path.isEmpty ? "/" : url.path
    }

    static func bodySummary(_ data: Data) -> String {
        let body = String(data: data, encoding: .utf8) ?? "\(data.count) bytes"
        let singleLine = body.replacingOccurrences(
            of: "\\s+",
            with: " ",
            options: .regularExpression
        )
        let redacted = singleLine.replacingOccurrences(
            of: #"(?i)(bearer\s+)[^\s,;"]+"#,
            with: "$1[redacted]",
            options: .regularExpression
        )
        .replacingOccurrences(
            of: #"(?i)(access_token|refresh_token|id_token|client_secret|password|pin|otp)(["'\s:=]+)[^,&;"'\s}]+"#,
            with: "$1$2[redacted]",
            options: .regularExpression
        )
        return String(redacted.prefix(600))
    }
}
