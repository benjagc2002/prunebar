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
            .frame(width: 400)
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
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(palette.primaryText)

            if store.isDemoMode {
                Text("DEMO")
                    .font(.system(size: 10, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(palette.secondaryText)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule(style: .continuous)
                            .fill(palette.cardBackground)
                    )
            }

            Spacer()

            if !store.repos.isEmpty {
                Text("\(store.repos.count) \(store.repos.count == 1 ? "repo" : "repos")")
                    .font(.system(size: 12.5))
                    .foregroundStyle(palette.tertiaryText)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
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
            let breakdown = store.breakdown
            VStack(spacing: 0) {
                if let error = store.errorMessage {
                    bannerView(
                        message: error,
                        icon: "exclamationmark.triangle.fill",
                        tint: palette.accent(for: .unpushed),
                        palette: palette
                    ) {
                        store.errorMessage = nil
                    }
                } else if let status = store.statusBanner {
                    bannerView(
                        message: status,
                        icon: "checkmark.circle.fill",
                        tint: palette.accent(for: .safe),
                        palette: palette
                    ) {
                        store.statusBanner = nil
                    }
                }

                heroView(breakdown: breakdown, palette: palette)

                Rectangle()
                    .fill(palette.divider)
                    .frame(height: 1)

                let groups = DiskBreakdown.grouped(store.allWorktrees)
                let largest = store.allWorktrees.map(\.sizeBytes).max() ?? 1
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(groups, id: \.safety) { group in
                            groupHeaderView(
                                safety: group.safety,
                                items: group.items,
                                palette: palette
                            )

                            ForEach(group.items) { item in
                                WorktreeRowView(
                                    item: item,
                                    palette: palette,
                                    now: now,
                                    sizeFraction: Double(item.sizeBytes) / Double(max(1, largest)),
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
                    .padding(.horizontal, 8)
                    .padding(.bottom, 16)
                }
                .frame(maxHeight: 290)
                // Soft fade at the bottom edge hints that the list scrolls.
                .mask(
                    VStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom)
                            .frame(height: 16)
                    }
                )
                .fixedSize(horizontal: false, vertical: store.allWorktrees.count <= 4)
            }
        }
    }

    // MARK: Hero

    @ViewBuilder
    private func heroView(breakdown: DiskBreakdown, palette: ThemePalette) -> some View {
        VStack(spacing: 14) {
            ZStack {
                SegmentedRing(segments: breakdown.segments, palette: palette)

                VStack(spacing: 0) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(breakdown.centerParts.value)
                            .font(.system(size: 50, weight: .bold))
                            .tracking(-1.5)
                            .foregroundStyle(palette.primaryText)
                        Text(breakdown.centerParts.unit)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(palette.secondaryText)
                    }
                    .monospacedDigit()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)

                    Text(breakdown.worktreeCountLabel)
                        .font(.system(size: 13))
                        .foregroundStyle(palette.tertiaryText)
                }
                .frame(width: 118)
            }

            headlineView(breakdown: breakdown, palette: palette)

            if let title = breakdown.pruneButtonTitle {
                Button {
                    store.requestCleanAllSafe()
                } label: {
                    Text(title)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(Color.black)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(
                            Capsule(style: .continuous)
                                .fill(palette.neonGreen)
                                .shadow(color: palette.isLight ? .clear : palette.neonGreen.opacity(0.30), radius: 10, y: 2)
                        )
                }
                .buttonStyle(.plain)
                .disabled(store.isScanning || store.isPerformingAction)
                .opacity(store.isScanning || store.isPerformingAction ? 0.5 : 1)
                .help("Remove all \(breakdown.safeCount) safe worktrees (\(ByteFormatter.format(breakdown.safeBytes))) after confirmation")
            }

            HStack(spacing: 6) {
                ForEach(DiskBreakdown.displayOrder, id: \.self) { safety in
                    legendChip(safety: safety, breakdown: breakdown, palette: palette)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 14)
    }

    @ViewBuilder
    private func headlineView(breakdown: DiskBreakdown, palette: ThemePalette) -> some View {
        Group {
            if let value = breakdown.headlineValue {
                Text(value).foregroundStyle(palette.accent(for: .safe))
                    + Text(" " + breakdown.headlineSuffix).foregroundStyle(palette.primaryText)
            } else {
                Text(breakdown.headlineSuffix).foregroundStyle(palette.secondaryText)
            }
        }
        .font(.system(size: 25, weight: .bold))
        .tracking(-0.5)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityLabel(breakdown.headline)
    }

    @ViewBuilder
    private func legendChip(safety: SafetyClass, breakdown: DiskBreakdown, palette: ThemePalette) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4.5) {
                Circle()
                    .fill(palette.accent(for: safety))
                    .frame(width: 7, height: 7)
                Text(safety.shortLabel)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.secondaryText)
                    .lineLimit(1)
            }
            Text(ByteFormatter.format(breakdown.bytes(for: safety)))
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(palette.primaryText)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(palette.cardBackground)
        )
        .help(safety.detailedLabel)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func groupHeaderView(safety: SafetyClass, items: [WorktreeItem], palette: ThemePalette) -> some View {
        let total = items.reduce(Int64(0)) { $0 + $1.sizeBytes }
        HStack(spacing: 6) {
            Text(safety.label)
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(palette.accent(for: safety))

            Text("\(items.count)")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.tertiaryText)

            Spacer()

            Text(ByteFormatter.format(total))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.tertiaryText)
                .monospacedDigit()
        }
        .padding(.horizontal, 10)
        .padding(.top, 10)
        .padding(.bottom, 3)
    }

    @ViewBuilder
    private func confirmationView(_ confirmation: PendingConfirmation, palette: ThemePalette) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            switch confirmation {
            case .removeSingle(let item):
                Text("Prune worktree?")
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
                    confirmTitle: "Prune (\(ByteFormatter.format(item.sizeBytes)))",
                    safety: .safe,
                    palette: palette
                )

            case .removeAllSafe(let items):
                let totalBytes = items.reduce(Int64(0)) { $0 + $1.sizeBytes }
                let hasCaches = items.contains { $0.hasRegenerableIgnoredFiles }

                HStack {
                    Text("Prune \(items.count) safe \(items.count == 1 ? "worktree" : "worktrees")?")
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
                    confirmTitle: "Prune \(items.count) safe (\(ByteFormatter.format(totalBytes)))",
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
        let accent = safety == .safe ? palette.neonGreen : palette.accent(for: safety)
        HStack(spacing: 8) {
            Button {
                store.cancelConfirmation()
            } label: {
                Text("Cancel")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(palette.primaryText)
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background(Capsule(style: .continuous).fill(palette.cardBackground))
                    .overlay(Capsule(style: .continuous).strokeBorder(palette.divider, lineWidth: 1))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)

            Button {
                Task { await store.executeConfirmedAction() }
            } label: {
                Text(confirmTitle)
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(Color.black)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity)
                    .frame(height: 36)
                    .background(Capsule(style: .continuous).fill(accent))
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.top, 4)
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
        HStack(spacing: 6) {
            if store.isScanning {
                ProgressView()
                    .controlSize(.mini)
                Text("Scanning…")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.tertiaryText)
            } else if let free = store.freeDiskBytes {
                Text("\(ByteFormatter.format(free)) free")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.tertiaryText)
                    .monospacedDigit()
            }

            Text("· branches are kept")
                .font(.system(size: 12))
                .foregroundStyle(palette.tertiaryText.opacity(0.8))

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
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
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
