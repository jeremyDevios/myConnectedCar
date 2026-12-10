import Foundation

/// Parser minimal de durées ISO8601 du type "PT3H15M30S" (utilisé par `remainingTime`).
enum ISO8601DurationParser {
    static func seconds(from duration: String) -> TimeInterval? {
        var value = duration
        guard value.hasPrefix("P") else { return nil }
        value.removeFirst()

        var total: TimeInterval = 0
        var number = ""
        var sawT = false

        for char in value {
            switch char {
            case "T":
                sawT = true
            case "0"..."9", ".", ",":
                number.append(char)
            default:
                guard let n = Double(number) else { return nil }
                number = ""
                switch char {
                case "D":
                    total += n * 86_400
                case "H":
                    total += n * 3_600
                case "M":
                    total += (sawT ? n : n * 60) * 60
                case "S":
                    total += n
                default:
                    return nil
                }
            }
        }
        return total
    }
}
