import SwiftUI

@main
enum PrunebarLauncher {
    static func main() {
        CLIDumpRunner.runIfRequested()
        PrunebarApp.main()
    }
}

struct PrunebarApp: App {
    @State private var store: WorktreeStore

    init() {
        SnapshotExporter.runIfRequested()
        let store = WorktreeStore()
        store.onFreed = { FreedIslandController.shared.show($0) }
        _store = State(initialValue: store)
        PrunebarEdge.shared.start(store: store)

        // `-islandDemo YES` drops the freed island once, a second after launch (visual check; no pruning involved).
        if UserDefaults.standard.bool(forKey: "islandDemo") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                MainActor.assumeIsolated {
                    FreedIslandController.shared.show(FreedSummary(bytes: 3_287_000_000, worktreeCount: 3))
                }
            }
        }
    }

    var body: some Scene {
        MenuBarExtra {
            PopoverView(store: store)
        } label: {
            let summary = store.menuBarSummary
            HStack(spacing: 4) {
                if let fraction = summary.safeFraction {
                    Image(nsImage: MenuBarIcon.image(safeFraction: fraction))
                        .renderingMode(.original)
                } else {
                    Image(systemName: "arrow.triangle.branch")
                }
                if let title = summary.title {
                    Text(title)
                        .monospacedDigit()
                }
            }
        }
        .menuBarExtraStyle(.window)

        Window("Prunebar Settings", id: "settings") {
            SettingsView(store: store)
        }
        .windowResizability(.contentSize)
        .defaultPosition(.center)
    }
}
