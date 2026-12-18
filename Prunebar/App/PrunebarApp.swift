import SwiftUI

@main
enum PrunebarLauncher {
    static func main() {
        CLIDumpRunner.runIfRequested()
        PrunebarApp.main()
    }
}

struct PrunebarApp: App {
    @State private var store = WorktreeStore()

    init() {
        SnapshotExporter.runIfRequested()
    }

    var body: some Scene {
        MenuBarExtra {
            PopoverView(store: store)
        } label: {
            let summary = store.menuBarSummary
            HStack(spacing: 4) {
                Image(systemName: summary.symbolName)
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
