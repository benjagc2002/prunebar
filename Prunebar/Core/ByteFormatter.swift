import Foundation

enum ByteFormatter {
    private static let kb: Double = 1_000
    private static let mb: Double = 1_000_000
    private static let gb: Double = 1_000_000_000
    private static let tb: Double = 1_000_000_000_000

    /// Formats a byte count using decimal (SI / macOS Finder) units, e.g. `587 MB`, `1.6 GB`, `11.8 GB`.
    static func format(_ bytes: Int64) -> String {
        let clamped = max(0, bytes)
        let value = Double(clamped)

        if value < kb {
            return "\(clamped) B"
        } else if value < mb {
            let scaled = value / kb
            if scaled < 10 {
                return formatDecimal(scaled, unit: "KB")
            }
            return "\(Int(scaled.rounded())) KB"
        } else if value < gb {
            let scaled = value / mb
            if scaled < 10 {
                return formatDecimal(scaled, unit: "MB")
            }
            return "\(Int(scaled.rounded())) MB"
        } else if value < tb {
            let scaled = value / gb
            return formatDecimal(scaled, unit: "GB")
        } else {
            let scaled = value / tb
            return formatDecimal(scaled, unit: "TB")
        }
    }

    private static func formatDecimal(_ value: Double, unit: String) -> String {
        let rounded = (value * 10).rounded() / 10
        return String(format: "%.1f %@", locale: Locale(identifier: "en_US_POSIX"), rounded, unit)
    }
}
