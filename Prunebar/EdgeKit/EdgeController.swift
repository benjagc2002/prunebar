import AppKit
import SwiftUI

/// Borderless, non-activating, never-key panel. Never steals focus.
final class EdgePanel: NSPanel {
    init() {
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isMovable = false
        isReleasedWhenClosed = false
        animationBehavior = .none
        ignoresMouseEvents = true
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Transparent to the pointer outside the open silhouette; a click inside goes to the controller.
final class EdgeHostingView: NSHostingView<EdgeSurfaceView> {
    weak var controller: EdgeController?

    required init(rootView: EdgeSurfaceView) { super.init(rootView: rootView) }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError() }

    override var acceptsFirstResponder: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        guard let controller, controller.isOpen, let window else { return nil }
        let inWindow = convert(point, from: superview)
        let global = CGPoint(x: window.frame.minX + inWindow.x,
                             y: window.frame.minY + (isFlipped ? bounds.height - inWindow.y : inWindow.y))
        return controller.layout.openContains(global) ? self : nil
    }

    override func mouseDown(with event: NSEvent) { controller?.clicked() }
}

/// Owns the panel, the pointer tracking and every reason the shape might be hidden.
/// The app passes in its colours, content and click action; nothing here knows which app it serves.
@Observable
@MainActor
final class EdgeController: NSObject {
    /// The user's choices; assigning persists them and re-lays the shape out.
    var configuration: EdgeConfiguration {
        didSet {
            guard configuration != oldValue else { return }
            configuration.save(to: defaults, prefix: keyPrefix)
            applyConfiguration()
        }
    }

    /// Turns the hint (and nothing else) from the accent colour to the attention colour.
    var needsAttention = false { didSet { model.needsAttention = needsAttention } }
    /// VoiceOver label and value for the shape; the app keeps them current.
    var accessibilityLabel = "" { didSet { model.accessibilityLabel = accessibilityLabel } }
    var accessibilityValue = "" { didSet { model.accessibilityValue = accessibilityValue } }

    private(set) var systemInfo = EdgeSystemInfo()
    private(set) var spotClaimed = false
    private(set) var displayNames: [String] = []
    private(set) var isFullScreenActive = false

    var isOpen: Bool { model.isOpen }
    var layout: EdgeLayout { model.layout }
    var warnings: [EdgeWarning] { EdgeWarning.warnings(for: configuration, system: systemInfo, spotClaimed: spotClaimed) }

    @ObservationIgnored let model: EdgeModel
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let keyPrefix: String
    @ObservationIgnored private let onClick: () -> Void
    @ObservationIgnored private let panel = EdgePanel()
    @ObservationIgnored private var host: EdgeHostingView?
    @ObservationIgnored private var closeTimer: Timer?
    @ObservationIgnored private var fullScreenTimer: Timer?
    @ObservationIgnored private var monitors: [Any] = []
    @ObservationIgnored private var currentScreen = EdgeScreen(frame: CGRect(x: 0, y: 0, width: 1440, height: 900))
    @ObservationIgnored private var started = false

    init(keyPrefix: String,
         defaults: UserDefaults = .standard,
         legacyEnabledKey: String? = nil,
         accent: Color,
         attention: Color = Color(.sRGB, red: 1, green: 0.27, blue: 0.23),
         content: @escaping EdgeContentBuilder,
         onClick: @escaping () -> Void) {
        self.keyPrefix = keyPrefix
        self.defaults = defaults
        self.onClick = onClick
        let config = EdgeConfiguration.load(from: defaults, prefix: keyPrefix, legacyEnabledKey: legacyEnabledKey)
        self.configuration = config
        let layout = EdgeLayout.make(placement: config.placement, size: config.size,
                                     screen: EdgeScreen(frame: CGRect(x: 0, y: 0, width: 1440, height: 900)))
        self.model = EdgeModel(layout: layout, accent: accent, attention: attention, content: content)
        super.init()
    }

    // MARK: Lifecycle

    func start() {
        guard !started else { return }
        started = true

        refreshAccessibility()
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(self, selector: #selector(refreshAccessibility),
                       name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
        ws.addObserver(self, selector: #selector(appLaunched(_:)), name: NSWorkspace.didLaunchApplicationNotification, object: nil)
        ws.addObserver(self, selector: #selector(appTerminated(_:)), name: NSWorkspace.didTerminateApplicationNotification, object: nil)
        ws.addObserver(self, selector: #selector(spaceChanged), name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        spotClaimed = EdgeReservedSpot.isClaimed(infoValues: NSWorkspace.shared.runningApplications.map(Self.reservationValue))

        let host = EdgeHostingView(rootView: EdgeSurfaceView(model: model))
        host.controller = self
        panel.contentView = host
        self.host = host

        // Pointer tracking without Accessibility permission: global + local mouseMoved monitors.
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged]
        if let g = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] _ in
            Task { @MainActor in self?.pointerMoved() }
        }) { monitors.append(g) }
        if let l = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] e in
            self?.pointerMoved(); return e
        }) { monitors.append(l) }

        fullScreenTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refreshFullScreen() }
        }
        refreshSystem()
        relayout()
    }

    /// Re-reads the Dock, Hot Corners and connected displays (the settings section calls this when it appears).
    func refreshSystem() {
        systemInfo = EdgeSystemInfo.read()
        displayNames = NSScreen.screens.map(\.localizedName)
    }

    // MARK: Layout

    private func applyConfiguration() {
        guard started else { return }
        closeNow()
        relayout()
    }

    private func relayout() {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { panel.orderOut(nil); return }
        displayNames = screens.map(\.localizedName)
        let infos = screens.map { EdgeDisplayInfo(name: $0.localizedName, frame: $0.frame) }
        let index = EdgeDisplayResolver.index(for: configuration.display, displays: infos, pointer: NSEvent.mouseLocation) ?? 0
        currentScreen = Self.edgeScreen(from: screens[index], dock: systemInfo.dock)
        let layout = EdgeLayout.make(placement: configuration.placement, size: configuration.size, screen: currentScreen)
        model.layout = layout
        panel.setFrame(layout.panelRect, display: true)
        host?.frame = NSRect(origin: .zero, size: layout.panelRect.size)
        refreshFullScreen()
    }

    static func edgeScreen(from screen: NSScreen, dock: EdgeDock) -> EdgeScreen {
        EdgeScreen(frame: screen.frame, visibleFrame: screen.visibleFrame,
                   notch: EdgeScreen.notch(topInset: screen.safeAreaInsets.top,
                                           leftAreaMaxX: screen.auxiliaryTopLeftArea?.maxX,
                                           rightAreaMinX: screen.auxiliaryTopRightArea?.minX),
                   dock: dock)
    }

    private func updateVisibility() {
        let show = EdgeVisibility.shouldShow(config: configuration, spotClaimed: spotClaimed, fullScreenActive: isFullScreenActive)
        if show {
            panel.orderFrontRegardless()
        } else {
            closeNow()
            panel.orderOut(nil)
        }
    }

    // MARK: Observers

    @objc private func refreshAccessibility() {
        let ws = NSWorkspace.shared
        model.reduceMotion = ws.accessibilityDisplayShouldReduceMotion
        model.increaseContrast = ws.accessibilityDisplayShouldIncreaseContrast
        model.reduceTransparency = ws.accessibilityDisplayShouldReduceTransparency
    }

    /// The app's `EdgeKitReservesRightEdge` Info.plist value, if any.
    private static func reservationValue(_ app: NSRunningApplication) -> Any? {
        app.bundleURL.flatMap { Bundle(url: $0)?.object(forInfoDictionaryKey: EdgeReservedSpot.infoKey) }
    }

    @objc private func appLaunched(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              EdgeReservedSpot.isClaimed(infoValues: [Self.reservationValue(app)]) else { return }
        spotClaimed = true
        updateVisibility()
    }

    @objc private func appTerminated(_ note: Notification) {
        guard let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
              EdgeReservedSpot.isClaimed(infoValues: [Self.reservationValue(app)]) else { return }
        // The terminating app can still be listed; judge by the rest.
        let others = NSWorkspace.shared.runningApplications.filter { $0.processIdentifier != app.processIdentifier }
        spotClaimed = EdgeReservedSpot.isClaimed(infoValues: others.map(Self.reservationValue))
        updateVisibility()
    }

    @objc private func screensChanged() {
        refreshSystem()
        relayout()
    }

    @objc private func spaceChanged() {
        relayout()
    }

    // MARK: Full screen

    private func refreshFullScreen() {
        var active = false
        if configuration.hideInFullScreen, configuration.enabled {
            let windows = Self.onScreenWindows()
            let menuLayer = Int(CGWindowLevelForKey(.mainMenuWindow))
            let menuBar = EdgeFullScreen.menuBarVisible(on: currentScreen, windows: windows.map { (layer: $0.layer, bounds: $0.bounds) }, menuLayer: menuLayer)
            let others = windows.filter { $0.layer == 0 && !$0.mine }.map(\.bounds)
            active = EdgeFullScreen.isFullScreen(screen: currentScreen, windowBounds: others, menuBarOnScreen: menuBar)
        }
        if active != isFullScreenActive { isFullScreenActive = active }
        updateVisibility()
    }

    /// On-screen windows (layer, AppKit-space bounds, ours?). Needs no Screen Recording permission:
    /// only layer, owner PID and bounds are read, never titles.
    private static func onScreenWindows() -> [(layer: Int, bounds: CGRect, mine: Bool)] {
        guard let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]],
              let primaryHeight = NSScreen.screens.first?.frame.height else { return [] }
        let me = ProcessInfo.processInfo.processIdentifier
        return list.compactMap { w in
            guard let layer = w[kCGWindowLayer as String] as? Int,
                  let dict = w[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: dict) else { return nil }
            let mine = (w[kCGWindowOwnerPID as String] as? Int32) == me
            return (layer, CGRect(x: r.minX, y: primaryHeight - r.maxY, width: r.width, height: r.height), mine)
        }
    }

    // MARK: Pointer

    private func pointerMoved() {
        guard panel.isVisible else { return }
        let p = NSEvent.mouseLocation
        if !model.isOpen, configuration.display == .pointer, !currentScreen.frame.contains(p) {
            relayout()
        }
        let inside = EdgePointerLogic.shouldBeOpen(wasOpen: model.isOpen, pointer: p, layout: model.layout)
        if model.isOpen {
            panel.ignoresMouseEvents = !model.layout.openContains(p)
            if inside {
                closeTimer?.invalidate(); closeTimer = nil
            } else if closeTimer == nil {
                // Linger a moment so a pointer that slips off the rim doesn't slam it shut.
                closeTimer = Timer.scheduledTimer(withTimeInterval: EdgeTiming.closeDelay, repeats: false) { [weak self] _ in
                    Task { @MainActor in self?.closeIfPointerAway() }
                }
            }
        } else if inside {
            model.isOpen = true
            panel.ignoresMouseEvents = false
        }
    }

    private func closeIfPointerAway() {
        closeTimer = nil
        guard model.isOpen else { return }
        if !EdgePointerLogic.shouldBeOpen(wasOpen: true, pointer: NSEvent.mouseLocation, layout: model.layout) { closeNow() }
    }

    private func closeNow() {
        closeTimer?.invalidate(); closeTimer = nil
        model.isOpen = false
        panel.ignoresMouseEvents = true
    }

    // MARK: Click

    func clicked() {
        guard model.isOpen else { return }
        onClick()
    }
}
