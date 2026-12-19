import SwiftUI

/// Donut split into class-colored arcs with rounded caps and small gaps, clockwise from 12 o'clock.
struct SegmentedRing: View {
    let segments: [RingSegment]
    let palette: ThemePalette
    var diameter: CGFloat = 172
    var lineWidth: CGFloat = 16
    var gap: CGFloat = 5
    var glow: Bool = true

    var body: some View {
        let radius = (diameter - lineWidth) / 2
        let circumference = 2 * CGFloat.pi * radius
        // Round caps extend `lineWidth / 2` past each trim end; shrink so neighbours keep `gap` between them.
        let inset = Double((lineWidth / 2 + gap / 2) / circumference)
        // A lone segment has no neighbours: no gap needed.
        let lone = segments.count == 1

        ZStack {
            Circle()
                .stroke(palette.ringTrack, lineWidth: lineWidth)

            ForEach(Array(segments.enumerated()), id: \.offset) { _, segment in
                let pad = lone ? 0 : inset
                let from = segment.start + pad
                let to = segment.end - pad
                let mid = (segment.start + segment.end) / 2
                let accent = palette.accent(for: segment.safety)

                Circle()
                    .trim(from: to > from ? from : mid, to: to > from ? to : mid + 0.0005)
                    .stroke(accent, style: StrokeStyle(lineWidth: lineWidth, lineCap: lone ? .butt : .round))
                    .shadow(color: glow && !palette.isLight ? accent.opacity(0.35) : .clear, radius: 7)
            }
        }
        .padding(lineWidth / 2)
        .rotationEffect(.degrees(-90))
        .frame(width: diameter, height: diameter)
    }
}

/// Single arc ring (row indicators, freed island, menu bar mock).
struct ProgressRing: View {
    let fraction: Double
    let color: Color
    let track: Color
    var size: CGFloat = 18
    var lineWidth: CGFloat = 3.5

    var body: some View {
        ZStack {
            Circle().stroke(track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, min(1, fraction)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
        }
        .padding(lineWidth / 2)
        .rotationEffect(.degrees(-90))
        .frame(width: size, height: size)
    }
}

/// Black island hanging from the top edge of the screen. The top corners flare outward in concave
/// fillets so the shape fuses with the display bezel; the bottom corners are rounded.
struct IslandShape: Shape {
    /// Artwork coordinate space (matches the reference mockup SVG).
    private static let art = CGSize(width: 300, height: 150)

    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: 0))
        p.addLine(to: CGPoint(x: 300, y: 0))
        p.addCurve(to: CGPoint(x: 280, y: 20), control1: CGPoint(x: 284, y: 0), control2: CGPoint(x: 280, y: 6))
        p.addLine(to: CGPoint(x: 280, y: 118))
        p.addCurve(to: CGPoint(x: 248, y: 150), control1: CGPoint(x: 280, y: 136), control2: CGPoint(x: 266, y: 150))
        p.addLine(to: CGPoint(x: 52, y: 150))
        p.addCurve(to: CGPoint(x: 20, y: 118), control1: CGPoint(x: 34, y: 150), control2: CGPoint(x: 20, y: 136))
        p.addLine(to: CGPoint(x: 20, y: 20))
        p.addCurve(to: CGPoint(x: 0, y: 0), control1: CGPoint(x: 20, y: 6), control2: CGPoint(x: 16, y: 0))
        p.closeSubpath()

        let scale = CGAffineTransform(scaleX: rect.width / Self.art.width, y: rect.height / Self.art.height)
        let move = CGAffineTransform(translationX: rect.minX, y: rect.minY)
        return p.applying(scale.concatenating(move))
    }
}
