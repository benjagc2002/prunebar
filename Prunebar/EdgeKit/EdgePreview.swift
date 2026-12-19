import SwiftUI

/// A stand-in screen with the shape on it, for snapshots and previews. Never used at runtime.
struct EdgePreviewScene: View {
    var screen: EdgeScreen
    var placement: EdgePlacement
    var size: EdgeSize = .medium
    var open: Bool
    var accent: Color
    var needsAttention = false
    var attention: Color = Color(.sRGB, red: 1, green: 0.27, blue: 0.23)
    var content: EdgeContentBuilder
    /// Animation frames: how open the shape is (overrides `open`), and where a drawn pointer sits on its way
    /// from `pointerRest` (0) to the collapsed hint (1). Both nil for still snapshots.
    var amount: Double? = nil
    var pointerTravel: Double? = nil
    var pointerRest: CGPoint = .zero

    var body: some View {
        let layout = EdgeLayout.make(placement: placement, size: size, screen: screen)
        let panel = layout.panelRect
        let offset = CGPoint(x: panel.minX - screen.frame.minX, y: screen.frame.maxY - panel.maxY)
        let menuBar: CGFloat = screen.notch?.height ?? 24
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: [Color(hex6: 0x6A3550), Color(hex6: 0x2B3F6E), Color(hex6: 0x1D5560)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [Color(hex6: 0xC9577A).opacity(0.6), .clear], center: UnitPoint(x: 0.85, y: 0.85),
                           startRadius: 10, endRadius: 360)
            Rectangle().fill(Color.black.opacity(0.22)).frame(height: menuBar)
            if let n = screen.notch {
                UnevenRoundedRectangle(bottomLeadingRadius: 9, bottomTrailingRadius: 9)
                    .fill(Color.black).frame(width: n.width, height: n.height)
                    .offset(x: screen.frame.width / 2 - n.width / 2)
            }
            EdgeSurfaceBody(open: amount ?? (open ? 1 : 0), layout: layout,
                            style: EdgeStyle(hint: needsAttention ? attention : accent, liveGlass: false, reduceMotion: true),
                            content: content, label: "", value: "")
                .offset(x: offset.x, y: offset.y)
            if let travel = pointerTravel {
                let hint = layout.hint(layout.dims(0)).center.applying(layout.localTransform(panelRect: panel))
                let target = CGPoint(x: hint.x + offset.x, y: hint.y + offset.y)
                EdgePreviewPointer()
                    .offset(x: pointerRest.x + (target.x - pointerRest.x) * travel,
                            y: pointerRest.y + (target.y - pointerRest.y) * travel)
            }
        }
        .frame(width: screen.frame.width, height: screen.frame.height, alignment: .topLeading)
        .clipped()
    }
}

/// The classic arrow, drawn (not captured), so animation frames never include a real screen.
struct EdgePreviewPointer: View {
    var body: some View {
        Path { p in
            p.move(to: .zero)
            p.addLine(to: CGPoint(x: 0, y: 17))
            p.addLine(to: CGPoint(x: 4.2, y: 13.2))
            p.addLine(to: CGPoint(x: 7, y: 19.6))
            p.addLine(to: CGPoint(x: 9.6, y: 18.5))
            p.addLine(to: CGPoint(x: 6.9, y: 12.3))
            p.addLine(to: CGPoint(x: 12.2, y: 12.3))
            p.closeSubpath()
        }
        .fill(Color.black, style: FillStyle())
        .overlay {
            Path { p in
                p.move(to: .zero)
                p.addLine(to: CGPoint(x: 0, y: 17))
                p.addLine(to: CGPoint(x: 4.2, y: 13.2))
                p.addLine(to: CGPoint(x: 7, y: 19.6))
                p.addLine(to: CGPoint(x: 9.6, y: 18.5))
                p.addLine(to: CGPoint(x: 6.9, y: 12.3))
                p.addLine(to: CGPoint(x: 12.2, y: 12.3))
                p.closeSubpath()
            }
            .stroke(Color.white, lineWidth: 1.2)
        }
        .frame(width: 13, height: 21, alignment: .topLeading)
        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
    }
}

/// The hover loop as frames: the pointer reaches the hint, the shape springs open with the live
/// timings, the pointer leaves, the shape lingers and closes.
enum EdgeDemoAnimation {
    struct Frame: Equatable { var amount: Double; var travel: Double }

    /// A SwiftUI-style spring (response, damping fraction) going from 0 to 1, `t` seconds in.
    static func spring(_ t: Double, response: Double, damping: Double) -> Double {
        guard t > 0 else { return 0 }
        let w0 = 2 * Double.pi / response
        if damping >= 1 { return 1 - exp(-w0 * t) * (1 + w0 * t) }
        let wd = w0 * (1 - damping * damping).squareRoot()
        return 1 - exp(-damping * w0 * t) * (cos(wd * t) + damping * w0 / wd * sin(wd * t))
    }

    static func frames(fps: Double = 30) -> [Frame] {
        func ease(_ x: Double) -> Double { let c = min(1, max(0, x)); return c * c * (3 - 2 * c) }
        let arrive = 1.0, leave = 3.4, linger = 0.45, end = 5.0
        let closeAt = leave + linger
        return (0..<Int(end * fps)).map { i in
            let t = Double(i) / fps
            let travel: Double
            if t < 0.35 { travel = 0 }
            else if t < arrive { travel = ease((t - 0.35) / (arrive - 0.35)) }
            else if t < leave { travel = 1 }
            else { travel = 1 - ease((t - leave) / 0.6) }
            let amount: Double
            if t < arrive { amount = 0 }
            else if t < closeAt {
                amount = spring(t - arrive, response: EdgeTiming.openResponse, damping: EdgeTiming.openDamping)
            } else {
                let from = spring(closeAt - arrive, response: EdgeTiming.openResponse, damping: EdgeTiming.openDamping)
                amount = from * (1 - spring(t - closeAt, response: EdgeTiming.closeResponse, damping: EdgeTiming.closeDamping))
            }
            return Frame(amount: max(0, amount), travel: travel)
        }
    }
}

private extension Color {
    init(hex6 v: UInt32) {
        self.init(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
