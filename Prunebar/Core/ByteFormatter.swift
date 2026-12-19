import Foundation

enum ByteFormatter {
    private static let kb: Double = 1_000
    private static let mb: Double = 1_000_000
    private static let gb: Double = 1_000_000_000
    private static let tb: Double = 1_000_000_000_000

    /// Formats a byte count using decimal (SI / macOS Finder) units, e.g. `587 MB`, `1.6 GB`, `11.8 GB`.
    static func format(_ bytes: Int64) -> String {
        let (value, unit) = parts(bytes)
        return "\(value) \(unit)"
    }

    /// The same formatting split into number and unit, e.g. `("1.6", "GB")`, so a view can set them in different sizes.
    static func parts(_ bytes: Int64) -> (value: String, unit: String) {
        let clamped = max(0, bytes)
        let value = Double(clamped)

        if value < kb {
            return ("\(clamped)", "B")
        } else if value < mb {
            let scaled = value / kb
            if scaled < 10 {
                return (formatDecimal(scaled), "KB")
            }
            return ("\(Int(scaled.rounded()))", "KB")
        } else if value < gb {
            let scaled = value / mb
            if scaled < 10 {
                return (formatDecimal(scaled), "MB")
            }
            return ("\(Int(scaled.rounded()))", "MB")
        } else if value < tb {
            return (formatDecimal(value / gb), "GB")
        } else {
            return (formatDecimal(value / tb), "TB")
        }
    }

    private static func formatDecimal(_ value: Double) -> String {
        let rounded = (value * 10).rounded() / 10
        return String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), rounded)
    }
}
