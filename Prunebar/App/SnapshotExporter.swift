import AppKit
import SwiftUI

/// Renders the demo popover in every appearance mode to PNG files and quits.
/// Used for README screenshots and visual checks: `Prunebar -demo YES -snapshot <dir>`.
@MainActor
enum SnapshotExporter {
    static func runIfRequested() {
        guard let dir = UserDefaults.standard.string(forKey: "snapshot") else { return }
        let output = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        let suite = UserDefaults(suiteName: "prunebar.snapshot") ?? .standard
        for mode in AppearanceMode.allCases {
            for scheme in [ColorScheme.light, .dark] {
                let store = WorktreeStore(defaults: suite, isDemoMode: true, startBackgroundTimer: false)
                store.appearanceMode = mode
                let view = PopoverView(store: store)
                    .environment(\.colorScheme, scheme)
                    .fixedSize()
                let host = NSHostingView(rootView: view)
                host.frame.size = host.fittingSize
                let window = NSWindow(
                    contentRect: NSRect(x: -10_000, y: -10_000, width: host.frame.width, height: host.frame.height),
                    styleMask: .borderless, backing: .buffered, defer: false
                )
                window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
                window.backgroundColor = NSColor(calibratedRed: 0.36, green: 0.29, blue: 0.56, alpha: 1)
                window.contentView = host
                window.orderFrontRegardless()
                host.layoutSubtreeIfNeeded()
                RunLoop.current.run(until: Date().addingTimeInterval(0.3))
                guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
                host.cacheDisplay(in: host.bounds, to: rep)
                let name = "popover-\(mode.rawValue)-\(scheme == .dark ? "dark" : "light").png"
                try? rep.representation(using: .png, properties: [:])?.write(to: output.appendingPathComponent(name))
                window.orderOut(nil)
            }
        }
        exit(0)
    }
}
