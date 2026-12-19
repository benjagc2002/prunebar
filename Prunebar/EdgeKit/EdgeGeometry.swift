import CoreGraphics
import Foundation

// All geometry here is pure and in AppKit screen coordinates (origin bottom-left, y up).
// The view converts to y-down panel-local coordinates with `EdgeLayout.localTransform`.

/// The hardware notch of a display.
struct EdgeNotch: Equatable, Sendable {
    var width: CGFloat
    var height: CGFloat
}

/// Where the Dock lives and whether it hides.
struct EdgeDock: Equatable, Sendable {
    var side: EdgeSide = .bottom
    var autohide = false

    /// Parses `com.apple.dock` preferences (`orientation`, `autohide`).
    static func parse(_ prefs: [String: Any]) -> EdgeDock {
        let side = (prefs["orientation"] as? String).flatMap(EdgeSide.init(rawValue:)) ?? .bottom
        let hide: Bool
        if let b = prefs["autohide"] as? Bool { hide = b }
        else if let n = prefs["autohide"] as? NSNumber { hide = n.boolValue }
        else { hide = false }
        return EdgeDock(side: side == .top ? .bottom : side, autohide: hide)
    }
}

/// One display as the layout sees it.
struct EdgeScreen: Equatable, Sendable {
    var frame: CGRect
    var visibleFrame: CGRect
    var notch: EdgeNotch?
    var dock = EdgeDock()

    init(frame: CGRect, visibleFrame: CGRect? = nil, notch: EdgeNotch? = nil, dock: EdgeDock = EdgeDock()) {
        self.frame = frame
        self.visibleFrame = visibleFrame ?? frame
        self.notch = notch
        self.dock = dock
    }

    /// How far a visible (not auto-hiding) Dock on `side` eats into this screen; 0 otherwise.
    func dockInset(for side: EdgeSide) -> CGFloat {
        guard dock.side == side, !dock.autohide else { return 0 }
        switch side {
        case .left: return max(0, visibleFrame.minX - frame.minX)
        case .right: return max(0, frame.maxX - visibleFrame.maxX)
        case .bottom: return max(0, visibleFrame.minY - frame.minY)
        case .top: return 0
        }
    }

    /// Notch from `safeAreaInsets.top` and the auxiliary areas' x-extents (left.maxX, right.minX).
    static func notch(topInset: CGFloat, leftAreaMaxX: CGFloat?, rightAreaMinX: CGFloat?) -> EdgeNotch? {
        guard topInset > 0 else { return nil }
        let width: CGFloat
        if let l = leftAreaMaxX, let r = rightAreaMinX, r > l { width = r - l } else { width = 200 }
        return EdgeNotch(width: width, height: topInset)
    }
}

/// Dimensions of the shape at one moment of the open animation.
/// Panels use `along` (extent along the screen edge, flares included) × `depth`; corners use `along` as the square's side.
struct EdgeDims: Equatable, Sendable {
    var along: CGFloat
    var depth: CGFloat
    var fillet: CGFloat
    var radius: CGFloat

    /// Linear blend; t may overshoot for springs (the fillet stays in range).
    func mixed(with o: EdgeDims, _ t: CGFloat) -> EdgeDims {
        let c = min(1, max(0, t))
        return EdgeDims(along: max(1, along + (o.along - along) * t), depth: max(1, depth + (o.depth - depth) * t),
                        fillet: max(1, fillet + (o.fillet - fillet) * c), radius: max(0, radius + (o.radius - radius) * c))
    }
}

/// The two outlines of a shape: `fill` closed against the screen edge, `outline` only the free (hairline) part.
struct EdgePaths {
    var fill: CGPath
    var outline: CGPath
}

struct EdgeLayout: Equatable, Sendable {
    static let fillet: CGFloat = 20
    static let openSlack: CGFloat = 1.08
    static let hotZoneDepth: CGFloat = 6
    static let hotZoneReach: CGFloat = 40
    static let panelPadding: CGFloat = 12
    static let edgeMargin: CGFloat = 8

    let kind: EdgeShapeKind
    /// Panels: the middle of the edge the shape hangs from. Corners: the corner point. Global, y up.
    let origin: CGPoint
    /// Unit vectors: along the edge (corners: horizontally into the screen) and into the screen (corners: vertically).
    let aAxis: CGVector
    let dAxis: CGVector
    let open: EdgeDims
    let collapsed: EdgeDims
    let screenFrame: CGRect
    let notchHeight: CGFloat

    var isCorner: Bool { if case .corner = kind { return true } else { return false } }

    // MARK: Construction

    static func make(placement: EdgePlacement, size: EdgeSize, screen: EdgeScreen) -> EdgeLayout {
        let f = screen.frame
        let fl = fillet
        switch placement {
        case .notch:
            let open = EdgeDims(along: size.notch.width, depth: size.notch.height, fillet: fl, radius: 36)
            let collapsed: EdgeDims
            if let n = screen.notch {
                collapsed = EdgeDims(along: n.width + 12, depth: n.height + 4, fillet: 6, radius: 5)
            } else {
                collapsed = EdgeDims(along: 160, depth: 12, fillet: 6, radius: 5)
            }
            return EdgeLayout(kind: .notch, origin: CGPoint(x: f.midX, y: f.maxY),
                              aAxis: CGVector(dx: 1, dy: 0), dAxis: CGVector(dx: 0, dy: -1),
                              open: open, collapsed: collapsed, screenFrame: f, notchHeight: screen.notch?.height ?? 0)
        case .topLeft, .topRight, .bottomLeft, .bottomRight:
            let corner = placement.corner!
            let left = corner == .topLeft || corner == .bottomLeft
            let top = corner == .topLeft || corner == .topRight
            let x = left ? f.minX + screen.dockInset(for: .left) : f.maxX - screen.dockInset(for: .right)
            let y = top ? f.maxY : f.minY + screen.dockInset(for: .bottom)
            let s = size.cornerRadius
            return EdgeLayout(kind: .corner(corner), origin: CGPoint(x: x, y: y),
                              aAxis: CGVector(dx: left ? 1 : -1, dy: 0), dAxis: CGVector(dx: 0, dy: top ? -1 : 1),
                              open: EdgeDims(along: s, depth: s, fillet: fl, radius: 0),
                              collapsed: EdgeDims(along: 22, depth: 22, fillet: 5, radius: 0),
                              screenFrame: f, notchHeight: screen.notch?.height ?? 0)
        case .left, .right, .bottom:
            let position = CGFloat(placement.position ?? EdgePlacement.defaultPosition)
            let along = size.drawer.height
            let depth = size.drawer.width
            let open = EdgeDims(along: along, depth: depth, fillet: fl, radius: 38)
            let collapsed = EdgeDims(along: 64, depth: 10, fillet: 5, radius: 4)
            let m = edgeMargin
            switch placement {
            case .bottom:
                let lo = f.minX + screen.dockInset(for: .left), hi = f.maxX - screen.dockInset(for: .right)
                let usable = max(0, hi - lo - along - 2 * m)
                let cx = usable > 0 ? lo + m + along / 2 + position * usable : (lo + hi) / 2
                return EdgeLayout(kind: .drawer(.bottom), origin: CGPoint(x: cx, y: f.minY + screen.dockInset(for: .bottom)),
                                  aAxis: CGVector(dx: 1, dy: 0), dAxis: CGVector(dx: 0, dy: 1),
                                  open: open, collapsed: collapsed, screenFrame: f, notchHeight: screen.notch?.height ?? 0)
            default:
                let isLeft: Bool = { if case .left = placement { return true } else { return false } }()
                let lo = screen.visibleFrame.minY, hi = screen.visibleFrame.maxY
                let usable = max(0, hi - lo - along - 2 * m)
                let cy = usable > 0 ? hi - m - along / 2 - position * usable : (lo + hi) / 2
                let x = isLeft ? f.minX + screen.dockInset(for: .left) : f.maxX - screen.dockInset(for: .right)
                return EdgeLayout(kind: .drawer(isLeft ? .left : .right), origin: CGPoint(x: x, y: cy),
                                  aAxis: CGVector(dx: 0, dy: 1), dAxis: CGVector(dx: isLeft ? 1 : -1, dy: 0),
                                  open: open, collapsed: collapsed, screenFrame: f, notchHeight: screen.notch?.height ?? 0)
            }
        }
    }

    // MARK: Mapping

    /// Canonical (a, d) → global point.
    func map(_ a: CGFloat, _ d: CGFloat) -> CGPoint {
        CGPoint(x: origin.x + a * aAxis.dx + d * dAxis.dx, y: origin.y + a * aAxis.dy + d * dAxis.dy)
    }

    func dims(_ t: CGFloat) -> EdgeDims { collapsed.mixed(with: open, t) }

    /// Global rect → y-down panel-local coordinates.
    func localTransform(panelRect: CGRect) -> CGAffineTransform {
        CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: -panelRect.minX, ty: panelRect.maxY)
    }

    // MARK: Rects

    func bounds(_ dims: EdgeDims) -> CGRect {
        if isCorner {
            return rect(map(0, 0), map(dims.along, dims.along))
        }
        return rect(map(-dims.along / 2, 0), map(dims.along / 2, dims.depth))
    }

    var openRect: CGRect { bounds(open) }
    var collapsedRect: CGRect { bounds(collapsed) }

    /// The window frame: the open shape plus room for the spring to overshoot, kept on the screen.
    var panelRect: CGRect {
        let r = openRect.insetBy(dx: -Self.panelPadding, dy: -Self.panelPadding).intersection(screenFrame)
        return r.isNull ? openRect : r
    }

    /// Thin strips at the spot that open the shape: 6 pt deep, collapsed extent ± 40 pt.
    var hoverZones: [CGRect] {
        let d = Self.hotZoneDepth
        let reach = Self.hotZoneReach
        if isCorner {
            let s = collapsed.along + reach
            return [rect(map(0, 0), map(d, s)), rect(map(0, 0), map(s, d))].map { $0.insetBy(dx: -1, dy: -1) }
        }
        let half = collapsed.along / 2 + reach
        return [rect(map(-half, 0), map(half, d)).insetBy(dx: -1, dy: -1)]
    }

    func hoverZonesContain(_ p: CGPoint) -> Bool { hoverZones.contains { $0.contains(p) } }

    // MARK: Hit testing

    /// Is `p` inside the open silhouette, grown by `slack` about the origin (no flicker at the rim)?
    func openContains(_ p: CGPoint, slack: CGFloat = 1) -> Bool {
        let q = CGPoint(x: origin.x + (p.x - origin.x) / slack, y: origin.y + (p.y - origin.y) / slack)
        return paths(open).fill.contains(q, using: .winding)
    }

    func collapsedContains(_ p: CGPoint) -> Bool {
        paths(collapsed).fill.contains(p, using: .winding)
    }

    // MARK: Content

    /// Where the app's content lives once open (global), so it never touches the rim or the hardware notch.
    var contentRect: CGRect {
        if isCorner {
            let rho = cornerArcRadius(open)
            let m: CGFloat = 14
            return rect(map(m, m), map(m + rho * 0.66, m + rho * 0.56))
        }
        let side = open.fillet + 16
        let top: CGFloat
        if case .notch = kind { top = notchHeight > 0 ? notchHeight + 6 : 20 } else { top = 14 }
        let bottom: CGFloat = 14
        return rect(map(-open.along / 2 + side, top), map(open.along / 2 - side, open.depth - bottom))
    }

    /// Capsule hint: centre (global) and whether its long axis is along `aAxis`.
    func hint(_ dims: EdgeDims) -> (center: CGPoint, longAxis: CGVector) {
        if isCorner {
            return (map(4, dims.along + 11), dAxis)
        }
        if case .notch = kind { return (map(0, max(2, dims.depth - 4)), aAxis) }
        return (map(0, min(4, dims.depth / 2)), aAxis)
    }

    // MARK: Paths

    func cornerArcRadius(_ d: EdgeDims) -> CGFloat {
        let l = (d.fillet * d.fillet + d.along * d.along).squareRoot()
        return l - d.fillet
    }

    func paths(_ dims: EdgeDims) -> EdgePaths {
        isCorner ? cornerPaths(dims) : panelPaths(dims)
    }

    private func panelPaths(_ dims: EdgeDims) -> EdgePaths {
        let A = dims.along, D = dims.depth
        let f = max(0.5, min(dims.fillet, A / 4, D / 2))
        let r = max(0, min(dims.radius, D - f, (A - 2 * f) / 2))
        let fill = CGMutablePath(), outline = CGMutablePath()
        let h = A / 2
        let p0 = map(-h, 0)
        fill.move(to: p0)
        arc(fill, center: map(-h, f), from: p0, to: map(-h + f, f))
        fill.addLine(to: map(-h + f, D - r))
        outline.move(to: map(-h + f, f))
        outline.addLine(to: map(-h + f, D - r))
        if r > 0.01 {
            arc(fill, center: map(-h + f + r, D - r), from: map(-h + f, D - r), to: map(-h + f + r, D))
            arc(outline, center: map(-h + f + r, D - r), from: map(-h + f, D - r), to: map(-h + f + r, D))
        }
        fill.addLine(to: map(h - f - r, D)); outline.addLine(to: map(h - f - r, D))
        if r > 0.01 {
            arc(fill, center: map(h - f - r, D - r), from: map(h - f - r, D), to: map(h - f, D - r))
            arc(outline, center: map(h - f - r, D - r), from: map(h - f - r, D), to: map(h - f, D - r))
        }
        fill.addLine(to: map(h - f, f)); outline.addLine(to: map(h - f, f))
        arc(fill, center: map(h, f), from: map(h - f, f), to: map(h, 0))
        fill.closeSubpath()
        return EdgePaths(fill: fill, outline: outline)
    }

    /// Quarter disc about the corner, joined to both screen edges by concave fillets tangent to edge and disc.
    private func cornerPaths(_ dims: EdgeDims) -> EdgePaths {
        let S = dims.along
        let f = max(0.5, min(dims.fillet, S / 3))
        let l = (f * f + S * S).squareRoot()
        let rho = l - f
        let k = rho / l                          // tangent point = corner + k * (fillet centre)
        let fill = CGMutablePath(), outline = CGMutablePath()
        let c = map(0, 0)
        fill.move(to: c)
        fill.addLine(to: map(0, S))
        let t1 = map(k * f, k * S), t2 = map(k * S, k * f)
        arc(fill, center: map(f, S), from: map(0, S), to: t1)
        arc(fill, center: c, from: t1, to: t2)
        arc(outline, center: c, from: t1, to: t2)
        arc(fill, center: map(S, f), from: t2, to: map(S, 0))
        fill.closeSubpath()
        return EdgePaths(fill: fill, outline: outline)
    }

    private func rect(_ p: CGPoint, _ q: CGPoint) -> CGRect {
        CGRect(x: min(p.x, q.x), y: min(p.y, q.y), width: abs(p.x - q.x), height: abs(p.y - q.y))
    }

    /// Minor arc about `center` from `p0` to `p1` (both on the circle).
    private func arc(_ path: CGMutablePath, center: CGPoint, from p0: CGPoint, to p1: CGPoint) {
        let r = hypot(p0.x - center.x, p0.y - center.y)
        guard r > 0.001 else { path.addLine(to: p1); return }
        let a0 = atan2(p0.y - center.y, p0.x - center.x), a1 = atan2(p1.y - center.y, p1.x - center.x)
        let cross = (p0.x - center.x) * (p1.y - center.y) - (p0.y - center.y) * (p1.x - center.x)
        if path.isEmpty { path.move(to: p0) }
        else if path.currentPoint != p0 { path.addLine(to: p0) }
        path.addArc(center: center, radius: r, startAngle: a0, endAngle: a1, clockwise: cross < 0)
    }
}
