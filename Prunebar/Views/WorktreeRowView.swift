import SwiftUI

struct WorktreeRowView: View {
    let item: WorktreeItem
    let palette: ThemePalette
    let now: Date
    let isBusy: Bool
    let isDisabled: Bool
    let onClean: () -> Void
    let onPush: () -> Void
    let onReveal: () -> Void
    let onCopyPath: () -> Void

    @State private var isHovered = false

    var body: some View {
        let dotStyle = palette.pillStyle(for: item.safety)

        HStack(spacing: 10) {
            Circle()
                .fill(dotStyle.text)
                .frame(width: 7, height: 7)
                .help(item.safety.detailedLabel)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.displayName)
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.primaryText)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Text(item.reasonLine(now: now))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.secondaryText)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 8)

            Text(ByteFormatter.format(item.sizeBytes))
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(palette.secondaryText)
                .monospacedDigit()
                .lineLimit(1)

            actionControl
                .frame(width: 64, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(isHovered ? palette.rowHoverBackground : .clear)
        )
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.12)) {
                isHovered = hovering
            }
        }
        .contextMenu {
            Button("Reveal in Finder") {
                onReveal()
            }
            Button("Copy Path") {
                onCopyPath()
            }
        }
        .help(rowTooltip)
    }

    @ViewBuilder
    private var actionControl: some View {
        if isBusy {
            ProgressView()
                .controlSize(.small)
                .frame(width: 24, height: 22)
        } else {
            switch item.safety {
            case .safe:
                ActionPillButton(
                    title: "Clean",
                    safety: .safe,
                    palette: palette,
                    isDisabled: isDisabled,
                    action: onClean
                )
                .help("Remove worktree with git worktree remove (branch is kept)")

            case .unpushed:
                if item.canPush {
                    ActionPillButton(
                        title: "Push",
                        safety: .unpushed,
                        palette: palette,
                        isDisabled: isDisabled,
                        action: onPush
                    )
                    .help("Push \(item.branch ?? "branch") with git push -u origin")
                } else {
                    StatusPillView(
                        safety: .unpushed,
                        label: "Head",
                        tooltip: "Detached HEAD with commits not on any remote",
                        palette: palette,
                        showDot: false
                    )
                }

            case .review:
                ActionPillButton(
                    title: "Reveal",
                    safety: .review,
                    palette: palette,
                    isDisabled: isDisabled,
                    action: onReveal
                )
                .help(reviewTooltip)

            case .dirtyLocked:
                StatusPillView(
                    safety: .dirtyLocked,
                    label: item.isLocked ? "Locked" : "Dirty",
                    tooltip: dirtyLockedTooltip,
                    palette: palette,
                    showDot: false
                )
            }
        }
    }

    private var rowTooltip: String {
        var lines = [ScanSettings.abbreviateHome(item.path)]
        if let branch = item.branch {
            lines.append("Branch: \(branch)")
        } else if item.isDetached {
            lines.append("Detached HEAD")
        }
        lines.append(item.reasonLine(now: now))
        if !item.valuableIgnoredPaths.isEmpty {
            lines.append("Ignored files to review: \(item.valuableIgnoredPaths.prefix(5).joined(separator: ", "))")
        }
        if let reason = item.lockReason, !reason.isEmpty {
            lines.append("Lock reason: \(reason)")
        }
        return lines.joined(separator: "\n")
    }

    private var reviewTooltip: String {
        let preview = item.valuableIgnoredPaths.prefix(4).joined(separator: ", ")
        return "Reveal in Finder to review ignored files: \(preview)"
    }

    private var dirtyLockedTooltip: String {
        var parts: [String] = []
        if item.dirtyCount > 0 {
            parts.append("\(item.dirtyCount) uncommitted/untracked \(item.dirtyCount == 1 ? "change" : "changes")")
        }
        if item.isLocked {
            if let reason = item.lockReason, !reason.isEmpty {
                parts.append("locked (\(reason))")
            } else {
                parts.append("locked")
            }
        }
        return "Protected: " + parts.joined(separator: ", ")
    }
}

private struct ActionPillButton: View {
    let title: String
    let safety: SafetyClass
    let palette: ThemePalette
    let isDisabled: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        let style = palette.pillStyle(for: safety)

        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(style.text)
                .lineLimit(1)
                .padding(.horizontal, 9)
                .padding(.vertical, 3.5)
                .background(
                    Capsule(style: .continuous)
                        .fill(style.background.opacity(isHovered ? 1.35 : 1.0))
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(style.border, lineWidth: 0.75)
                )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .opacity(isDisabled ? 0.5 : 1.0)
        .onHover { hovering in
            isHovered = hovering
        }
    }
}
