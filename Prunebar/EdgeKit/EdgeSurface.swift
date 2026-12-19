import AppKit
import SwiftUI

/// Builds the app's content for an open shape: `kind` says which layout, `size` is the room it has.
typealias EdgeContentBuilder = @MainActor (EdgeShapeKind, CGSize) -> AnyView

/// Observable state the surface draws from. The controller owns and mutates it.
@Observable
@MainActor
final class EdgeModel {
    var layout: EdgeLayout
    var isOpen = false
    var needsAttention = false
    var reduceMotion = false
    var increaseContrast = false
    var reduceTransparency = false
    var accessibilityLabel = ""
    var accessibilityValue = ""
    /// Real behind-window glass. Offscreen snapshots draw nothing for the material, so they fake it.
    var liveGlass = true
    @ObservationIgnored var accent: Color
    @ObservationIgnored var attention: Color
    @ObservationIgnored var content: EdgeContentBuilder

    init(layout: EdgeLayout, accent: Color, attention: Color, content: @escaping EdgeContentBuilder) {
        self.layout = layout
        self.accent = accent
        self.attention = attention
        self.content = content
    }

    var style: EdgeStyle {
        EdgeStyle(hint: needsAttention ? attention : accent, reduceTransparency: reduceTransparency,
                  increaseContrast: increaseContrast, liveGlass: liveGlass, reduceMotion: reduceMotion)
    }
}

struct EdgeStyle {
    var hint: Color
    var reduceTransparency = false
    var increaseContrast = false
    var liveGlass = true
    var reduceMotion = false
}

/// Panel-sized. Collapsed it is a tiny version of the shape plus a hint; hovering springs it open.
struct EdgeSurfaceView: View {
    @Bindable var model: EdgeModel

    var body: some View {
        EdgeSurfaceBody(open: model.isOpen ? 1 : 0, layout: model.layout, style: model.style,
                        content: model.content, label: model.accessibilityLabel, value: model.accessibilityValue)
            .animation(animation, value: model.isOpen)
    }

    private var animation: Animation {
        if model.reduceMotion { return .easeOut(duration: EdgeTiming.reducedMotionDuration) }
        return model.isOpen
            ? .spring(response: EdgeTiming.openResponse, dampingFraction: EdgeTiming.openDamping)
            : .spring(response: EdgeTiming.closeResponse, dampingFraction: EdgeTiming.closeDamping)
    }
}

/// Everything that depends on how open the shape is; `open` animates per frame.
struct EdgeSurfaceBody: View, Animatable {
    var open: Double
    var layout: EdgeLayout
    var style: EdgeStyle
    var content: EdgeContentBuilder
    var label = ""
    var value = ""

    nonisolated var animatableData: Double {
        get { open }
        set { open = newValue }
    }

    var body: some View {
        let t = CGFloat(open)
        let panel = layout.panelRect
        var tf = layout.localTransform(panelRect: panel)
        let dims = layout.dims(t)
        let paths = layout.paths(dims)
        let fill = Path(paths.fill.copy(using: &tf) ?? paths.fill)
        let outline = Path(paths.outline.copy(using: &tf) ?? paths.outline)
        let c = max(0, min(1, (open - EdgeTiming.contentStart) / (1 - EdgeTiming.contentStart)))

        ZStack(alignment: .topLeading) {
            EdgeGlass(fill: fill, layout: layout, dims: dims, transform: tf, panel: panel, style: style)
            fill.fill(Color.black).opacity(max(0, 1 - open * 2.2))   // collapsed it is just bezel
            outline.stroke(Color.white.opacity(style.increaseContrast ? 0.30 : 0.13), lineWidth: 0.5)

            hint(dims: dims, transform: tf)

            if c > 0.001 {
                let r = layout.contentRect.applying(tf)
                content(layout.kind, r.size)
                    .frame(width: r.width, height: r.height, alignment: .topLeading)
                    .clipped()
                    .scaleEffect(0.96 + 0.04 * c)
                    .opacity(c)
                    .position(x: r.midX, y: r.midY)
                    .allowsHitTesting(false)
            }
        }
        .frame(width: panel.width, height: panel.height, alignment: .topLeading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: label))
        .accessibilityValue(Text(verbatim: value))
        .accessibilityAddTraits(.isButton)
    }

    @ViewBuilder
    private func hint(dims: EdgeDims, transform tf: CGAffineTransform) -> some View {
        let h = layout.hint(dims)
        let p = h.center.applying(tf)
        let vertical = abs(h.longAxis.dy) > abs(h.longAxis.dx)
        Capsule()
            .fill(style.hint)
            .frame(width: vertical ? 2 : 14, height: vertical ? 14 : 2)
            .position(x: p.x, y: p.y)
            .opacity(max(0, 1 - open * 3))
    }
}

/// Solid black where the shape touches the screen edge, dissolving into smoked glass inward.
struct EdgeGlass: View {
    var fill: Path
    var layout: EdgeLayout
    var dims: EdgeDims
    var transform: CGAffineTransform
    var panel: CGRect
    var style: EdgeStyle

    var body: some View {
        ZStack {
            if style.reduceTransparency {
                fill.fill(Color.black)
            } else {
                if style.liveGlass {
                    EdgeBehindWindowGlass().clipShape(fill)
                } else {
                    fill.fill(Color(white: 0.12).opacity(0.35))
                }
                overlay
            }
        }
    }

    /// Black overlay: 1 at the edge, `tail` alpha deep inside.
    @ViewBuilder
    private var overlay: some View {
        let tail = style.increaseContrast ? 0.88 : 0.5
        let gradient = Gradient(stops: [
            .init(color: .black, location: 0),
            .init(color: .black.opacity(0.96), location: 0.3),
            .init(color: .black.opacity(tail), location: 1),
        ])
        if layout.isCorner {
            let reach = layout.cornerArcRadius(dims)
            // One fade away from each screen edge; they stack in the corner.
            let edgeFade = Gradient(stops: [
                .init(color: .black, location: 0),
                .init(color: .black.opacity(0.96), location: 0.25),
                .init(color: .black.opacity(style.increaseContrast ? 0.8 : 0.3), location: 0.7),
                .init(color: .black.opacity(style.increaseContrast ? 0.8 : 0.3), location: 1),
            ])
            ZStack {
                fill.fill(LinearGradient(gradient: edgeFade, startPoint: unit(0, 0), endPoint: unit(reach, 0)))
                fill.fill(LinearGradient(gradient: edgeFade, startPoint: unit(0, 0), endPoint: unit(0, reach)))
            }
        } else {
            fill.fill(LinearGradient(gradient: gradient, startPoint: unit(0, 0), endPoint: unit(0, dims.depth)))
        }
    }

    /// Canonical (a, d) point → unit point of the panel.
    private func unit(_ a: CGFloat, _ d: CGFloat) -> UnitPoint {
        let p = layout.map(a, d).applying(transform)
        return UnitPoint(x: p.x / max(panel.width, 1), y: p.y / max(panel.height, 1))
    }
}

/// System material blurred from whatever is behind the panel (wallpaper, windows).
struct EdgeBehindWindowGlass: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        v.appearance = NSAppearance(named: .darkAqua)
        return v
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
