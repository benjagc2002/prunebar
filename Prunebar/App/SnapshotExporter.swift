import AppKit
import SwiftUI

/// Renders the demo UI to PNG files and quits. Used for README screenshots and visual checks:
/// `Prunebar -demo YES -snapshot <dir>` writes `popover-dark.png`, `popover-light.png`,
/// `popover-glass.png`, `freed-island.png` and `menubar-icon.png`.
@MainActor
enum SnapshotExporter {
    static func runIfRequested() {
        guard let dir = snapshotDirectoryArgument() else { return }
        let output = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)

        let suite = UserDefaults(suiteName: "prunebar.snapshot") ?? .standard
        for mode in [AppearanceMode.dark, .light, .glass] {
            let scheme: ColorScheme = mode == .light ? .light : .dark
            let store = WorktreeStore(defaults: suite, isDemoMode: true, startBackgroundTimer: false)
            store.appearanceMode = mode

            let popover = PopoverView(store: store)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(mode == .light ? 0.5 : 0.12), lineWidth: 1)
                )
                .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
                .padding(28)
                .background(Wallpaper(variant: mode == .light ? .dawn : .dusk))
                .fixedSize()
            render(popover, scheme: scheme, to: output.appendingPathComponent("popover-\(mode.rawValue).png"))
        }

        // Freed island hanging from the top edge of a wallpaper.
        let scene = CGSize(width: 520, height: 230)
        let island = ZStack(alignment: .top) {
            Wallpaper(variant: .sea)
            FreedIslandView(summary: FreedSummary(bytes: 3_287_000_000, worktreeCount: 3), animated: false)
        }
        .frame(width: scene.width, height: scene.height)
        render(island, scheme: .dark, to: output.appendingPathComponent("freed-island.png"))

        // Menu bar icon, enlarged, on a dark and a light bar (developer check, not used in the README).
        let icons = HStack(spacing: 0) {
            iconStrip(background: Color(hex: 0x1B1B1D), fraction: 0.58, title: "3.3 GB")
            iconStrip(background: Color(hex: 0xE9E9EB), fraction: 0.58, title: "3.3 GB", dark: false)
        }
        render(icons, scheme: .dark, to: output.appendingPathComponent("menubar-icon.png"))

        exportEdgeKit(to: output.appendingPathComponent("edgekit", isDirectory: true))

        exit(0)
    }

    /// EdgeKit: the drawer, notch and a corner open and collapsed, with demo data, nothing to free, and a nearly full disk.
    static func exportEdgeKit(to dir: URL) {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let suite = UserDefaults(suiteName: "prunebar.snapshot.edge") ?? .standard
        let store = WorktreeStore(defaults: suite, isDemoMode: true, startBackgroundTimer: false)
        let demo = store.edgeSummary
        let clean = EdgeSummary(breakdown: DiskBreakdown(items: store.allWorktrees.filter { $0.safety != .safe }),
                                freeBytes: demo.freeBytes, volumeBytes: demo.volumeBytes)
        let low = EdgeSummary(breakdown: demo.breakdown, freeBytes: 38_000_000_000, volumeBytes: demo.volumeBytes)

        let frame = CGRect(x: 0, y: 0, width: 900, height: 560)
        let plain = EdgeScreen(frame: frame, visibleFrame: CGRect(x: 0, y: 70, width: 900, height: 466))
        let notched = EdgeScreen(frame: frame, visibleFrame: CGRect(x: 0, y: 70, width: 900, height: 458),
                                 notch: EdgeNotch(width: 200, height: 32))
        let cases: [(String, EdgeSummary, EdgeScreen, EdgePlacement, Bool)] = [
            ("drawer-left", demo, plain, .left(position: 0.35), true),
            ("drawer-left", demo, plain, .left(position: 0.35), false),
            ("drawer-left-clean", clean, plain, .left(position: 0.35), true),
            ("drawer-left-lowdisk", low, plain, .left(position: 0.35), false),
            ("notch", demo, notched, .notch, true),
            ("notch-clean", clean, notched, .notch, true),
            ("corner-bottomRight", demo, plain, .bottomRight, true),
            ("corner-bottomRight-clean", clean, plain, .bottomRight, true),
            ("corner-topLeft", low, plain, .topLeft, true),
        ]
        for (name, summary, screen, placement, isOpen) in cases {
            let content: EdgeContentBuilder = { kind, size in
                AnyView(PrunebarEdgeContent(summary: summary, kind: kind, size: size))
            }
            let scene = EdgePreviewScene(screen: screen, placement: placement, open: isOpen,
                                         accent: PrunebarEdge.accent, needsAttention: summary.needsAttention,
                                         attention: PrunebarEdge.attention, content: content)
            render(scene.environment(\.colorScheme, .dark).fixedSize(), scheme: .dark,
                   to: dir.appendingPathComponent("\(name)-\(isOpen ? "open" : "collapsed").png"))
        }
        // `-edgeAnimation YES`: the hover loop as numbered frames for the README GIF.
        if UserDefaults.standard.bool(forKey: "edgeAnimation") {
            let anim = dir.appendingPathComponent("anim", isDirectory: true)
            try? FileManager.default.createDirectory(at: anim, withIntermediateDirectories: true)
            for (i, f) in EdgeDemoAnimation.frames().enumerated() {
                let url = anim.appendingPathComponent(String(format: "frame-%03d.png", i))
                let content: EdgeContentBuilder = { kind, size in
                    AnyView(PrunebarEdgeContent(summary: demo, kind: kind, size: size))
                }
                let scene = EdgePreviewScene(screen: plain, placement: .left(position: 0.35), open: false,
                                             accent: PrunebarEdge.accent, needsAttention: demo.needsAttention,
                                             attention: PrunebarEdge.attention, content: content,
                                             amount: f.amount, pointerTravel: f.travel, pointerRest: CGPoint(x: 400, y: 330))
                render(scene.environment(\.colorScheme, .dark).fixedSize(), scheme: .dark, to: url)
            }
        }
        for (code, path) in [("en", Bundle.main.path(forResource: "en", ofType: "lproj")),
                             ("es", Bundle.main.path(forResource: "es", ofType: "lproj"))] {
            guard let path, let bundle = Bundle(path: path) else { continue }
            EdgeL10n.bundle = bundle
            let view = EdgeSettingsSnapshot(configuration: EdgeConfiguration(placement: PrunebarEdge.defaultPlacement))
                .environment(\.colorScheme, .dark).fixedSize()
            render(view, scheme: .dark, to: dir.appendingPathComponent("settings-\(code).png"))
        }
        EdgeL10n.bundle = .main
    }

    private static func iconStrip(background: Color, fraction: Double, title: String, dark: Bool = true) -> some View {
        HStack(spacing: 4) {
            Image(nsImage: MenuBarIcon.image(safeFraction: fraction))
            Text(title).font(.system(size: 13)).monospacedDigit()
                .foregroundStyle(dark ? Color.white : Color.black)
            Spacer().frame(width: 12)
            Image(systemName: "arrow.triangle.branch")
                .foregroundStyle(dark ? Color.white : Color.black)
        }
        .padding(.horizontal, 12)
        .frame(width: 160, height: 28)
        .background(background)
        .scaleEffect(3, anchor: .center)
        .frame(width: 480, height: 84)
        .clipped()
    }

    private static func snapshotDirectoryArgument() -> String? {
        if let dir = UserDefaults.standard.string(forKey: "snapshot"), !dir.isEmpty {
            return dir
        }
        let args = ProcessInfo.processInfo.arguments
        if let idx = args.firstIndex(of: "-snapshot"), idx + 1 < args.count {
            return args[idx + 1]
        }
        return nil
    }

    private static func render<V: View>(_ view: V, scheme: ColorScheme, to destination: URL) {
        let host = NSHostingView(rootView: view.environment(\.colorScheme, scheme))
        host.frame.size = host.fittingSize

        let window = NSWindow(
            contentRect: NSRect(x: -10_000, y: -10_000, width: host.frame.width, height: host.frame.height),
            styleMask: .borderless,
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.backgroundColor = .black
        window.contentView = host
        window.orderFrontRegardless()
        host.layoutSubtreeIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(1.0))

        defer { window.orderOut(nil) }
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return }
        host.cacheDisplay(in: host.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: destination)
    }
}

/// The EdgeKit settings section inside a grouped form, as it sits in the Settings window.
private struct EdgeSettingsSnapshot: View {
    @State var configuration: EdgeConfiguration

    init(configuration: EdgeConfiguration) {
        _configuration = State(initialValue: configuration)
    }

    var body: some View {
        Form {
            EdgeSettingsSection(configuration: $configuration, warnings: [],
                                displayNames: ["Built-in Retina Display"], accent: PrunebarEdge.accent)
        }
        .formStyle(.grouped)
        .frame(width: 470, height: 560)
    }
}

/// Wallpaper-like gradient so translucent and black surfaces read naturally in offscreen PNGs.
private struct Wallpaper: View {
    enum Variant { case dusk, dawn, sea }
    let variant: Variant

    var body: some View {
        ZStack {
            switch variant {
            case .dusk:
                LinearGradient(colors: [Color(hex: 0x5B3CC4), Color(hex: 0x1D1640), Color(hex: 0x0A0818)],
                               startPoint: .topTrailing, endPoint: .bottomLeading)
                RadialGradient(colors: [Color(hex: 0x78FFAA, opacity: 0.45), .clear],
                               center: .bottomLeading, startRadius: 0, endRadius: 420)
            case .dawn:
                LinearGradient(colors: [Color(hex: 0xBFD7FF), Color(hex: 0xE9D5FF), Color(hex: 0xFFE3D3)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
            case .sea:
                LinearGradient(colors: [Color(hex: 0x2A8FB5), Color(hex: 0x163A5C), Color(hex: 0x0C1424)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [Color(hex: 0xFF6028, opacity: 0.7), .clear],
                               center: .bottomTrailing, startRadius: 0, endRadius: 380)
            }
        }
    }
}
