import AppKit
import SwiftUI

struct SettingsView: View {
    @Bindable var store: WorktreeStore

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if store.isDemoMode {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(.secondary)
                    Text("Demo Mode is active. Filesystem scanning and git operations are disabled.")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .background(Color.primary.opacity(0.05))

                Divider()
            }

            Form {
                Section {
                    if store.settings.roots.isEmpty {
                        Text("No scan folders configured.")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(store.settings.roots, id: \.self) { root in
                            HStack(spacing: 8) {
                                Image(systemName: "folder")
                                    .foregroundStyle(.secondary)
                                Text(ScanSettings.abbreviateHome(root))
                                    .font(.system(size: 12.5, design: .monospaced))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                Button {
                                    store.removeRootFolder(root)
                                } label: {
                                    Image(systemName: "minus.circle")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .disabled(store.isDemoMode)
                                .help("Remove folder")
                            }
                        }
                    }

                    HStack(spacing: 8) {
                        Button("Add Folder…") {
                            pickRootFolder()
                        }
                        .disabled(store.isDemoMode)

                        Spacer()

                        Button("Reset Defaults") {
                            store.resetDefaultRoots()
                        }
                        .disabled(store.isDemoMode)
                    }

                    Stepper(
                        value: Binding(
                            get: { store.settings.depth },
                            set: { store.updateDepth($0) }
                        ),
                        in: ScanSettings.minDepth ... ScanSettings.maxDepth
                    ) {
                        LabeledContent("Scan Depth") {
                            Text("\(store.settings.depth)")
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                        }
                    }
                    .disabled(store.isDemoMode)
                } header: {
                    Text("Repositories")
                } footer: {
                    Text("Finds main git repositories up to the configured depth and inspects all linked worktrees via `git worktree list` (including `.claude/worktrees/*` and sibling directories).")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }

                EdgeSettingsView(controller: PrunebarEdge.shared.controller)

                Section {
                    Picker("Panel Appearance", selection: $store.appearanceMode) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    Text(appearanceFooterText)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Appearance")
                }

                Section {
                    Text("Prunebar rescans automatically every 30 minutes and when opening the menu bar panel (throttled to once per minute). Branches are never deleted.")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Behavior & Safety")
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 470, height: store.isDemoMode ? 700 : 660)
    }

    private var appearanceFooterText: String {
        if store.appearanceMode == .glass && reduceTransparency {
            return "Reduce Transparency is enabled in System Settings — falling back to Dark."
        }
        return store.appearanceMode.description
    }

    private func pickRootFolder() {
        let panel = NSOpenPanel()
        panel.title = "Choose Root Folder to Scan"
        panel.prompt = "Add"
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = true
        panel.canChooseFiles = false

        guard panel.runModal() == .OK, let url = panel.url else {
            return
        }
        store.addRootFolder(url.path)
    }
}
