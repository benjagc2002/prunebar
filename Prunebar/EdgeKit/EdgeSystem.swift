import AppKit
import CoreGraphics
import Foundation

/// Hot Corners the user configured in System Settings (`wvous-*-corner`; a value above 1 means an action is set).
struct EdgeHotCorners: Equatable, Sendable {
    var active: Set<EdgeCorner> = []

    static let keys: [(EdgeCorner, String)] = [
        (.topLeft, "wvous-tl-corner"), (.topRight, "wvous-tr-corner"),
        (.bottomLeft, "wvous-bl-corner"), (.bottomRight, "wvous-br-corner"),
    ]

    static func parse(_ prefs: [String: Any]) -> EdgeHotCorners {
        var set: Set<EdgeCorner> = []
        for (corner, key) in keys {
            let value = (prefs[key] as? NSNumber)?.intValue ?? (prefs[key] as? Int) ?? 0
            if value > 1 { set.insert(corner) }
        }
        return EdgeHotCorners(active: set)
    }
}

/// What the Dock and Hot Corners say right now (read-only: nothing here changes a system setting).
struct EdgeSystemInfo: Equatable, Sendable {
    var dock = EdgeDock()
    var hotCorners = EdgeHotCorners()

    static func parse(dockPreferences prefs: [String: Any]) -> EdgeSystemInfo {
        EdgeSystemInfo(dock: .parse(prefs), hotCorners: .parse(prefs))
    }

    static func read() -> EdgeSystemInfo {
        let keys = ["orientation", "autohide"] + EdgeHotCorners.keys.map(\.1)
        var prefs: [String: Any] = [:]
        for key in keys {
            if let v = CFPreferencesCopyAppValue(key as CFString, "com.apple.dock" as CFString) { prefs[key] = v }
        }
        return parse(dockPreferences: prefs)
    }
}

/// Another app can reserve the middle of the right edge by declaring
/// `EdgeKitReservesRightEdge = YES` in its Info.plist. While such an app runs, a shape placed
/// there steps aside instead of fighting it for the pointer.
enum EdgeReservedSpot {
    static let infoKey = "EdgeKitReservesRightEdge"
    static let reservedPositions: ClosedRange<Double> = 0.35...0.65

    /// `infoValues`: each running app's value for `infoKey` (nil when absent).
    static func isClaimed(infoValues: [Any?]) -> Bool {
        infoValues.contains { ($0 as? Bool) == true || ($0 as? NSNumber)?.boolValue == true }
    }

    /// The only spot that can be reserved: the right edge, around its middle.
    static func covers(_ placement: EdgePlacement) -> Bool {
        if case .right = placement, let p = placement.position { return reservedPositions.contains(p) }
        return false
    }

    static func hides(_ placement: EdgePlacement, spotClaimed: Bool) -> Bool {
        spotClaimed && covers(placement)
    }
}

/// Inline warnings the settings section shows.
enum EdgeWarning: Equatable, Sendable {
    case hotCorner(EdgeCorner)
    case dockAutohide(EdgeSide)
    case spotReserved

    static func warnings(for config: EdgeConfiguration, system: EdgeSystemInfo, spotClaimed: Bool) -> [EdgeWarning] {
        var out: [EdgeWarning] = []
        if let corner = config.placement.corner, system.hotCorners.active.contains(corner) {
            out.append(.hotCorner(corner))
        }
        if system.dock.autohide, config.placement.touchedSides.contains(system.dock.side) {
            out.append(.dockAutohide(system.dock.side))
        }
        if EdgeReservedSpot.hides(config.placement, spotClaimed: spotClaimed) {
            out.append(.spotReserved)
        }
        return out
    }
}

struct EdgeDisplayInfo: Equatable, Sendable {
    var name: String
    var frame: CGRect
}

enum EdgeDisplayResolver {
    /// Index of the display that hosts the shape. `displays[0]` is the one with the menu bar.
    /// A named display that is not connected falls back to the menu-bar display.
    static func index(for choice: EdgeDisplayChoice, displays: [EdgeDisplayInfo], pointer: CGPoint) -> Int? {
        guard !displays.isEmpty else { return nil }
        switch choice {
        case .menuBar: return 0
        case .pointer: return displays.firstIndex { $0.frame.contains(pointer) } ?? 0
        case .named(let name): return displays.firstIndex { $0.name == name } ?? 0
        }
    }
}

/// Is an app covering `screen` in full screen? (Pure: window bounds are passed in, in AppKit coordinates.)
enum EdgeFullScreen {
    /// Full screen = the system menu bar is not drawn on this screen AND another app's window covers it.
    /// (On notched Macs the menu bar is exactly the notch height, so `visibleFrame` alone can't tell a
    /// zoomed window from a full-screen one — the menu-bar window is the reliable signal.)
    static func isFullScreen(screen: EdgeScreen, windowBounds: [CGRect], menuBarOnScreen: Bool) -> Bool {
        guard !menuBarOnScreen else { return false }
        let notchH = screen.notch?.height ?? 0
        return windowBounds.contains { w in
            w.width >= screen.frame.width - 1 && w.height >= screen.frame.height - notchH - 1
                && w.midX > screen.frame.minX && w.midX < screen.frame.maxX
        }
    }

    /// Whether a main-menu-level window (the system menu bar) spans the top of `screen`.
    /// `windows` are (layer, AppKit-space bounds) pairs.
    static func menuBarVisible(on screen: EdgeScreen, windows: [(layer: Int, bounds: CGRect)], menuLayer: Int) -> Bool {
        windows.contains { w in
            w.layer == menuLayer && w.bounds.width >= screen.frame.width * 0.9
                && abs(w.bounds.maxY - screen.frame.maxY) < 2
                && w.bounds.midX > screen.frame.minX && w.bounds.midX < screen.frame.maxX
        }
    }
}

/// Everything that decides whether the shape is on screen at all.
enum EdgeVisibility {
    static func shouldShow(config: EdgeConfiguration, spotClaimed: Bool, fullScreenActive: Bool) -> Bool {
        guard config.enabled else { return false }
        if EdgeReservedSpot.hides(config.placement, spotClaimed: spotClaimed) { return false }
        if config.hideInFullScreen && fullScreenActive { return false }
        return true
    }
}

/// Open when the pointer reaches the hot strip; stays open while it is inside the silhouette (× slack).
enum EdgePointerLogic {
    static func shouldBeOpen(wasOpen: Bool, pointer: CGPoint, layout: EdgeLayout) -> Bool {
        wasOpen ? layout.openContains(pointer, slack: EdgeLayout.openSlack) : layout.hoverZonesContain(pointer)
    }
}

/// Behaviour constants shared by controller and tests.
enum EdgeTiming {
    static let closeDelay: TimeInterval = 0.45
    static let openResponse = 0.42, openDamping = 0.74
    static let closeResponse = 0.32, closeDamping = 0.95
    static let reducedMotionDuration = 0.12
    /// Content starts fading in once the shape is this far open.
    static let contentStart = 0.45
}
