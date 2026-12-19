import AppKit
import Observation
import SwiftUI

/// Prunebar's side of EdgeKit: its colours, its content per shape, and what a click does.
@MainActor
final class PrunebarEdge {
    static let shared = PrunebarEdge()

    static let keyPrefix = "prunebar.edge."
    static let accent = Color(hex: 0x2BE37A)
    static let attention = Color(hex: 0xFF453A)
    static let defaultPlacement = EdgePlacement.left(position: 0.35)

    private(set) var store: WorktreeStore?
    let controller: EdgeController
    private var started = false

    private init() {
        let defaults = UserDefaults.standard
        controller = EdgeController(
            keyPrefix: Self.keyPrefix,
            defaults: defaults,
            accent: Self.accent,
            attention: Self.attention,
            content: { kind, size in
                // Called from SwiftUI's body, so the store is read lazily.
                guard let store = PrunebarEdge.shared.store else { return AnyView(EmptyView()) }
                return AnyView(PrunebarEdgeContent(summary: store.edgeSummary, kind: kind, size: size))
            },
            onClick: { PrunebarEdge.shared.clicked() }
        )
        // Nothing stored yet: start on the left edge instead of EdgeKit's generic notch default.
        if defaults.data(forKey: EdgeConfiguration.storageKey(prefix: Self.keyPrefix)) == nil {
            controller.configuration.placement = Self.defaultPlacement
        }
    }

    func start(store: WorktreeStore) {
        guard !started else { return }
        // Unit tests host the app; they must not put a panel on the screen.
        guard NSClassFromString("XCTestCase") == nil else { return }
        started = true
        self.store = store
        controller.start()
        sync()
        track()
    }

    private func track() {
        guard let store else { return }
        withObservationTracking {
            _ = store.edgeSummary
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.sync()
                self?.track()
            }
        }
    }

    private func sync() {
        guard let store else { return }
        let summary = store.edgeSummary
        controller.needsAttention = summary.needsAttention
        controller.accessibilityLabel = NSLocalizedString("prunebar.edge.a11y.label", comment: "")
        controller.accessibilityValue = summary.accessibilityValue(
            safeFormat: NSLocalizedString("prunebar.edge.a11y.safe", comment: ""),
            cleanText: NSLocalizedString("prunebar.edge.a11y.clean", comment: ""),
            lowDiskText: NSLocalizedString("prunebar.edge.a11y.low", comment: "")
        )
    }

    // MARK: Click

    /// A click on the compact "Prune N" button stages the same confirmation as the popover's button;
    /// any other click just opens the popover. Nothing is deleted from here: the confirmation lives in the popover.
    private func clicked() {
        if let store, controller.layout.kind.isDrawer,
           EdgePruneButton.hit(NSEvent.mouseLocation, contentRect: controller.layout.contentRect),
           !store.isScanning, !store.isPerformingAction {
            store.requestCleanAllSafe()
            Self.openPopover(onlyIfClosed: true)
        } else {
            Self.openPopover(onlyIfClosed: false)
        }
    }

    // MARK: Popover

    /// Opens the menu-bar popover by clicking the app's own status item. Never activates the app itself.
    static func openPopover(onlyIfClosed: Bool) {
        if onlyIfClosed, popoverIsVisible { return }
        statusButton()?.performClick(nil)
    }

    private static var popoverIsVisible: Bool {
        NSApp.windows.contains { $0.isVisible && String(describing: type(of: $0)).contains("MenuBarExtra") }
    }

    private static func statusButton() -> NSStatusBarButton? {
        for window in NSApp.windows where String(describing: type(of: window)).contains("StatusBar") {
            if let button = find(in: window.contentView) { return button }
        }
        return nil
    }

    private static func find(in view: NSView?) -> NSStatusBarButton? {
        guard let view else { return nil }
        if let b = view as? NSStatusBarButton { return b }
        for sub in view.subviews { if let b = find(in: sub) { return b } }
        return nil
    }
}

private extension EdgeShapeKind {
    var isDrawer: Bool { if case .drawer = self { true } else { false } }
}
