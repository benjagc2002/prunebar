import AppKit
import SwiftUI

/// Tiny ring for the menu bar: the green arc is the share of worktree disk usage that is safe to free.
enum MenuBarIcon {
    static let size = NSSize(width: 18, height: 18)

    static func image(safeFraction: Double) -> NSImage {
        let fraction = max(0.06, min(1, safeFraction))
        let image = NSImage(size: size, flipped: false) { rect in
            let lineWidth: CGFloat = 3
            let inset = lineWidth / 2 + 1
            let ring = rect.insetBy(dx: inset, dy: inset)
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let radius = ring.width / 2

            // Neutral track that reads on both light and dark menu bars.
            let track = NSBezierPath()
            track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
            track.lineWidth = lineWidth
            NSColor(white: 0.5, alpha: 0.55).setStroke()
            track.stroke()

            // Safe arc: clockwise from 12 o'clock (AppKit angles run counter-clockwise from 3 o'clock).
            let arc = NSBezierPath()
            arc.appendArc(
                withCenter: center,
                radius: radius,
                startAngle: 90,
                endAngle: 90 - 360 * fraction,
                clockwise: true
            )
            arc.lineWidth = lineWidth
            arc.lineCapStyle = .round
            NSColor(srgbRed: 0x2B / 255, green: 0xE3 / 255, blue: 0x7A / 255, alpha: 1).setStroke()
            arc.stroke()
            return true
        }
        image.isTemplate = false
        return image
    }
}
