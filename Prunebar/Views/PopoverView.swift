import AppKit
import SwiftUI

struct PopoverView: View {
    @Bindable var store: WorktreeStore

    @Environment(\.colorScheme) private var systemColorScheme
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast
    @Environment(\.openWindow) private var openWindow

    private var palette: ThemePalette {
        let resolved = ResolvedAppearance.resolve(
            mode: store.appearanceMode,
            systemColorScheme: systemColorScheme,
            reduceTransparency: reduceTransparency
        )
        return ThemePalette(
            resolved: resolved,
            increaseContrast: colorSchemeContrast == .increased
        )
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let currentPalette = palette

            VStack(spacing: 0) {
                headerView(palette: currentPalette)

                Rectangle()
                    .fill(currentPalette.divider)
                    .frame(height: 1)

                if let confirmation = store.pendingConfirmation {
                    confirmationView(confirmation, palette: currentPalette)
                } else {
                    contentView(palette: currentPalette, now: context.date)
                }

                Rectangle()
                    .fill(currentPalette.divider)
                    .frame(height: 1)

                footerView(palette: currentPalette)
            }
            .frame(width: 416)
            .background(PanelBackgroundView(palette: currentPalette))
            .environment(\.colorScheme, currentPalette.preferredColorScheme)
        }
        .onAppear {
            store.rescanIfStale()
        }
    }

    @ViewBuilder
    private func headerView(palette: ThemePalette) -> some View {
        HStack(spacing: 8) {
            Text("Prunebar")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.primaryText)

            if store.isDemoMode {
                Text("DEMO")
                    .font(.system(size: 9.5, weight: .bold))
                    .tracking(0.5)
                    .foregroundStyle(palette.secondaryText)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 2)
                    .background(
                        Capsule(style: .continuous)
                            .fill(palette.bannerBackground)
                    )
            }

            Spacer()

            let safeCount = store.safeWorktrees.count
            if safeCount > 0 && store.pendingConfirmation == nil {
                let safeStyle = palette.pillStyle(for: .safe)
                Button {
                    store.requestCleanAllSafe()
                } label: {
                    HStack(spacing: 5) {
                        Text("Clean \(safeCount) safe")
                            .font(.system(size: 11, weight: .semibold))
                        Text("·")
                            .opacity(0.65)
                        Text(ByteFormatter.format(store.reclaimableBytes))
                            .font(.system(size: 11, weight: .semibold))
                            .monospacedDigit()
                    }
                    .foregroundStyle(safeStyle.text)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 3.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(safeStyle.background)
                    )
                    .overlay(
                        Capsule(style: .continuous)
                            .strokeBorder(safeStyle.border, lineWidth: 0.75)
                    )
                }
                .buttonStyle(.plain)
                .disabled(store.isScanning || store.isPerformingAction)
                .help("Remove all \(safeCount) safe worktrees (\(ByteFormatter.format(store.reclaimableBytes))) after confirmation")
            } else if !store.allWorktrees.isEmpty {
                let count = store.allWorktrees.count
                Text("\(count) \(count == 1 ? "worktree" : "worktrees")")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.tertiaryText)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    @ViewBuilder
    private func contentView(palette: ThemePalette, now: Date) -> some View {
        if store.isScanning && store.repos.isEmpty {
            VStack(spacing: 10) {
                ProgressView()
                    .controlSize(.small)
                Text("Scanning git worktrees…")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.secondaryText)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 36)
        } else if store.repos.isEmpty {
            emptyStateView(palette: palette)
        } else {
            VStack(spacing: 0) {
                if let error = store.errorMessage {
                    bannerView(
                        message: error,
                        icon: "exclamationmark.triangle.fill",
                        tint: palette.pillStyle(for: .dirtyLocked).text,
                        palette: palette
                    ) {
                        store.errorMessage = nil
                    }
                } else if let status = store.statusBanner {
                    bannerView(
                        message: status,
                        icon: "checkmark.circle.fill",
                        tint: palette.pillStyle(for: .safe).text,
                        palette: palette
                    ) {
                        store.statusBanner = nil
                    }
                }

                let totalRows = store.allWorktrees.count
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(Array(store.repos.enumerated()), id: \.element.id) { index, group in
                            if index > 0 {
                                Rectangle()
                                    .fill(palette.divider)
                                    .frame(height: 1)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                            }

                            repoHeaderView(group: group, palette: palette)

                            ForEach(group.worktrees) { item in
                                WorktreeRowView(
                                    item: item,
                                    palette: palette,
                                    now: now,
                                    isBusy: store.activeWorktreeID == item.id,
                                    isDisabled: store.isPerformingAction || store.isScanning,
                                    onClean: { store.requestClean(item) },
                                    onPush: { store.requestPush(item) },
                                    onReveal: { store.revealInFinder(item) },
                                    onCopyPath: { store.copyPath(item) }
                                )
                            }
                        }
                    }
                    .padding(.horizontal, 6)
                    .padding(.vertical, 6)
                }
                .frame(maxHeight: 380)
                .fixedSize(horizontal: false, vertical: totalRows <= 6)
            }
        }
    }

    @ViewBuilder
    private func repoHeaderView(group: RepoGroup, palette: ThemePalette) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "folder")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.tertiaryText)

            Text(group.repoName)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.secondaryText)
                .lineLimit(1)

            Spacer()

            Text(ByteFormatter.format(group.totalSizeBytes))
                .font(.system(size: 11))
                .foregroundStyle(palette.tertiaryText)
                .monospacedDigit()
        }
        .padding(.horizontal, 10)
        .padding(.top, 4)
        .padding(.bottom, 2)
    }

    @ViewBuilder
    private func confirmationView(_ confirmation: PendingConfirmation, palette: ThemePalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            switch confirmation {
            case .removeSingle(let item):
                Text("Remove worktree?")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.primaryText)

                HStack {
                    Text(item.displayName)
                        .font(.system(size: 12, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.primaryText)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer()
                    Text(ByteFormatter.format(item.sizeBytes))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.secondaryText)
                        .monospacedDigit()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(palette.bannerBackground)
                )

                Text("Runs `git worktree remove` and `git worktree prune`. Branch `\(item.branch ?? "HEAD")` is kept.")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                if item.hasRegenerableIgnoredFiles {
                    Text("Contains regenerable ignored files (\(item.regenerableIgnoredPaths.prefix(3).joined(separator: ", "))). `--force` will be used only if required to clear those caches.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.tertiaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                confirmationButtons(
                    confirmTitle: "Remove (\(ByteFormatter.format(item.sizeBytes)))",
                    safety: .safe,
                    palette: palette
                )

            case .removeAllSafe(let items):
                let totalBytes = items.reduce(Int64(0)) { $0 + $1.sizeBytes }
                let hasCaches = items.contains { $0.hasRegenerableIgnoredFiles }

                HStack {
                    Text("Clean \(items.count) safe \(items.count == 1 ? "worktree" : "worktrees")?")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.primaryText)
                    Spacer()
                    Text(ByteFormatter.format(totalBytes))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.pillStyle(for: .safe).text)
                        .monospacedDigit()
                }

                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(items) { item in
                            HStack(spacing: 6) {
                                Text(item.repoName)
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.tertiaryText)
                                Text("/")
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.tertiaryText)
                                Text(item.displayName)
                                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                                    .foregroundStyle(palette.primaryText)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer()
                                Text(ByteFormatter.format(item.sizeBytes))
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.secondaryText)
                                    .monospacedDigit()
                            }
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                }
                .frame(maxHeight: 150)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(palette.bannerBackground)
                )

                Text("Branches are kept — nothing is deleted from git history.")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondaryText)

                if hasCaches {
                    Text("Some worktrees contain regenerable caches (e.g. node_modules, build). `--force` is used only when those caches are the sole leftover.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.tertiaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                confirmationButtons(
                    confirmTitle: "Clean \(items.count) Safe (\(ByteFormatter.format(totalBytes)))",
                    safety: .safe,
                    palette: palette
                )

            case .pushBranch(let item):
                let branch = item.branch ?? item.displayName
                Text("Push unpushed commits?")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.primaryText)

                Text("git push -u origin \(branch)")
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.primaryText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(palette.bannerBackground)
                    )

                Text("Pushes \(item.unpushedCommitCount) local \(item.unpushedCommitCount == 1 ? "commit" : "commits") from \(item.repoName) to origin so the worktree can be safely cleaned.")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                confirmationButtons(
                    confirmTitle: "Push to Origin",
                    safety: .unpushed,
                    palette: palette
                )
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
    }

    @ViewBuilder
    private func confirmationButtons(
        confirmTitle: String,
        safety: SafetyClass,
        palette: ThemePalette
    ) -> some View {
        let style = palette.pillStyle(for: safety)
        HStack(spacing: 8) {
            Spacer()

            Button("Cancel") {
                store.cancelConfirmation()
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .keyboardShortcut(.cancelAction)

            Button {
                Task { await store.executeConfirmedAction() }
            } label: {
                Text(confirmTitle)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(style.text)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4.5)
                    .background(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(style.background)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .strokeBorder(style.border, lineWidth: 0.75)
                    )
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private func emptyStateView(palette: ThemePalette) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.circle")
                .font(.system(size: 22, weight: .light))
                .foregroundStyle(palette.pillStyle(for: .safe).text)

            Text("No linked worktrees found")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(palette.primaryText)

            if store.settings.roots.isEmpty {
                Text("Add a folder in Settings to start scanning git repositories.")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.secondaryText)
                    .multilineTextAlignment(.center)

                Button("Open Settings…") {
                    openSettingsWindow()
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .padding(.top, 4)
            } else {
                let rootsPreview = store.settings.roots
                    .map { ScanSettings.abbreviateHome($0) }
                    .joined(separator: ", ")
                Text("Scanned \(rootsPreview) (depth \(store.settings.depth)).")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondaryText)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func bannerView(
        message: String,
        icon: String,
        tint: Color,
        palette: ThemePalette,
        onDismiss: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(tint)

            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(palette.secondaryText)
                .lineLimit(2)

            Spacer(minLength: 4)

            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.tertiaryText)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(palette.bannerBackground)
    }

    @ViewBuilder
    private func footerView(palette: ThemePalette) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Branches are kept · nothing is deleted from git")
                .font(.system(size: 10.5))
                .foregroundStyle(palette.tertiaryText)

            HStack(spacing: 6) {
                if store.isScanning {
                    ProgressView()
                        .controlSize(.mini)
                    Text("Scanning…")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.tertiaryText)
                } else if let free = store.freeDiskBytes {
                    HStack(spacing: 4) {
                        Image(systemName: "internaldrive")
                            .font(.system(size: 10))
                        Text("\(ByteFormatter.format(free)) free")
                            .monospacedDigit()
                    }
                    .font(.system(size: 11))
                    .foregroundStyle(palette.tertiaryText)
                }

                Spacer()

                FooterIconButton(
                    systemName: "arrow.clockwise",
                    tooltip: "Rescan now",
                    palette: palette,
                    isDisabled: store.isScanning || store.isPerformingAction
                ) {
                    Task { await store.refresh(forceSizeRefresh: true) }
                }

                FooterIconButton(
                    systemName: "gearshape",
                    tooltip: "Settings",
                    palette: palette
                ) {
                    openSettingsWindow()
                }

                FooterIconButton(
                    systemName: "power",
                    tooltip: "Quit Prunebar",
                    palette: palette
                ) {
                    NSApplication.shared.terminate(nil)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private func openSettingsWindow() {
        openWindow(id: "settings")
        NSApp.activate()
    }
}

private struct FooterIconButton: View {
    let systemName: String
    let tooltip: String
    let palette: ThemePalette
    var isDisabled: Bool = false
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(
                    isDisabled
                        ? palette.tertiaryText.opacity(0.45)
                        : (isHovered ? palette.primaryText : palette.secondaryText)
                )
                .frame(width: 24, height: 24)
                .background(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(isHovered && !isDisabled ? palette.rowHoverBackground : .clear)
                )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .onHover { hovering in
            isHovered = hovering
        }
        .help(tooltip)
        .accessibilityLabel(tooltip)
    }
}
