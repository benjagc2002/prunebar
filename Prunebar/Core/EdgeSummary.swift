import CoreGraphics
import Foundation

/// What the screen-edge shape shows, as plain values so the rules are unit-testable.
struct EdgeSummary: Equatable, Sendable {
    /// Below this share of free space on the volume the edge hint turns to the attention colour.
    static let lowDiskThreshold = 0.10

    let breakdown: DiskBreakdown
    let freeBytes: Int64?
    let volumeBytes: Int64?

    /// Free space as a share of the volume, nil when either number is unknown.
    var freeFraction: Double? {
        guard let freeBytes, let volumeBytes, volumeBytes > 0 else { return nil }
        return Double(freeBytes) / Double(volumeBytes)
    }

    /// Attention only for a nearly full disk. Having things to prune is not attention.
    var needsAttention: Bool {
        guard let fraction = freeFraction else { return false }
        return fraction < Self.lowDiskThreshold
    }

    var safeBytes: Int64 { breakdown.safeBytes }
    var safeCount: Int { breakdown.safeCount }
    var isClean: Bool { safeBytes <= 0 }

    /// VoiceOver value. The formats come from Localizable (`%@` is the size), so tests can pass literals.
    func accessibilityValue(safeFormat: String, cleanText: String, lowDiskText: String) -> String {
        var value = isClean ? cleanText : String(format: safeFormat, ByteFormatter.format(safeBytes))
        if needsAttention { value += ", " + lowDiskText }
        return value
    }
}

/// Where the compact "Prune N" button sits inside the drawer, and whether a click landed on it.
/// The edge surface sends every click to one handler, so the app tells the button apart by position.
enum EdgePruneButton {
    static let size = CGSize(width: 76, height: 26)
    /// Extra reach around the button so a near miss still counts.
    static let slack: CGFloat = 4

    /// `contentRect` and `point` are in global screen coordinates (origin bottom-left); the button hugs
    /// the bottom-right corner of the content.
    static func rect(in contentRect: CGRect) -> CGRect {
        CGRect(x: contentRect.maxX - size.width, y: contentRect.minY, width: size.width, height: size.height)
    }

    static func hit(_ point: CGPoint, contentRect: CGRect) -> Bool {
        rect(in: contentRect).insetBy(dx: -slack, dy: -slack).contains(point)
    }
}
