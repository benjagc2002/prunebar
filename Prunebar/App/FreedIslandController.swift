import AppKit
import SwiftUI

/// Borderless panel that can never become key or main and never activates the app.
final class IslandPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    init(frame: NSRect) {
        super.init(
            contentRect: frame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .statusBar
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isMovable = false
        ignoresMouseEvents = true
        becomesKeyOnlyIfNeeded = true
    }
}

/// Drops the "freed" island from the top edge of the main screen, then lifts it away after a few seconds.
/// It is shown with `orderFrontRegardless()` and never calls `NSApp.activate`, so it cannot steal focus.
@MainActor
final class FreedIslandController {
    static let shared = FreedIslandController()
    static let visibleDuration: TimeInterval = 4

    private var panel: IslandPanel?
    private var hideWork: DispatchWorkItem?

    private init() {}

    func show(_ summary: FreedSummary) {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        dismiss(animated: false)

        let size = FreedIslandView.size
        let resting = NSRect(
            x: screen.frame.midX - size.width / 2,
            y: screen.frame.maxY - size.height,
            width: size.width,
            height: size.height
        )
        let hidden = resting.offsetBy(dx: 0, dy: size.height)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        let panel = IslandPanel(frame: reduceMotion ? resting : hidden)
        let host = NSHostingView(rootView: FreedIslandView(summary: summary))
        host.frame = NSRect(origin: .zero, size: size)
        panel.contentView = host
        panel.alphaValue = reduceMotion ? 0 : 1
        self.panel = panel
        panel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = reduceMotion ? 0.25 : 0.55
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1.0)
            if reduceMotion {
                panel.animator().alphaValue = 1
            } else {
                panel.animator().setFrame(resting, display: true)
            }
        }

        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.dismiss(animated: true) }
        }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.visibleDuration, execute: work)
    }

    private func dismiss(animated: Bool) {
        hideWork?.cancel()
        hideWork = nil
        guard let panel else { return }
        self.panel = nil

        guard animated else {
            panel.orderOut(nil)
            return
        }
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let lifted = panel.frame.offsetBy(dx: 0, dy: panel.frame.height)
        NSAnimationContext.runAnimationGroup({ context in
            context.duration = 0.35
            context.timingFunction = CAMediaTimingFunction(name: .easeIn)
            if reduceMotion {
                panel.animator().alphaValue = 0
            } else {
                panel.animator().setFrame(lifted, display: true)
            }
        }, completionHandler: {
            MainActor.assumeIsolated { panel.orderOut(nil) }
        })
    }
}
