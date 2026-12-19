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

    var body: some View {
        let layout = EdgeLayout.make(placement: placement, size: size, screen: screen)
        let panel = layout.panelRect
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
            EdgeSurfaceBody(open: open ? 1 : 0, layout: layout,
                            style: EdgeStyle(hint: needsAttention ? attention : accent, liveGlass: false, reduceMotion: true),
                            content: content, label: "", value: "")
                .offset(x: panel.minX - screen.frame.minX, y: screen.frame.maxY - panel.maxY)
        }
        .frame(width: screen.frame.width, height: screen.frame.height, alignment: .topLeading)
        .clipped()
    }
}

private extension Color {
    init(hex6 v: UInt32) {
        self.init(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
