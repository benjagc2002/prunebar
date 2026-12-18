import Foundation

enum WorktreeClassifier {
    /// Classifies a linked worktree using deterministic safety rules:
    /// 1. Locked or dirty (uncommitted/untracked changes) -> `.dirtyLocked`
    /// 2. Detached HEAD -> reachable from remote ? (valuable ignored ? `.review` : `.safe`) : `.unpushed`
    /// 3. Named branch -> merged into default OR pushed/reachable on remote ? (valuable ignored ? `.review` : `.safe`) : `.unpushed`
    static func classify(_ signals: ClassificationSignals) -> SafetyClass {
        if signals.isLocked || signals.dirtyCount > 0 {
            return .dirtyLocked
        }

        let isBackedUp: Bool
        if signals.isDetached {
            isBackedUp = signals.isReachableFromRemote
        } else {
            isBackedUp = signals.isMergedIntoDefault || signals.isPushedToRemote || signals.isReachableFromRemote
        }

        guard isBackedUp else {
            return .unpushed
        }

        if !signals.valuableIgnoredPaths.isEmpty {
            return .review
        }

        return .safe
    }

    /// Formats the compact one-line reason displayed under a worktree's path.
    static func reasonLine(for item: WorktreeItem, now: Date = Date()) -> String {
        var parts: [String] = []

        switch item.safety {
        case .safe:
            if item.isPrunable {
                parts.append("prunable")
            }
            if item.isDetached {
                parts.append("detached")
                parts.append("on remote")
            } else {
                if item.isMergedIntoDefault {
                    parts.append("merged")
                }
                if item.isPushedToRemote {
                    parts.append("pushed")
                }
                if parts.isEmpty {
                    parts.append("clean")
                }
            }

        case .review:
            if item.isMergedIntoDefault {
                parts.append("merged")
            } else if item.isPushedToRemote {
                parts.append("pushed")
            }
            let count = item.valuableIgnoredPaths.count
            let sample = item.valuableIgnoredPaths.prefix(2).map { path -> String in
                let trimmed = path.hasSuffix("/") ? String(path.dropLast()) : path
                return (trimmed as NSString).lastPathComponent
            }.joined(separator: ", ")
            if count == 1, !sample.isEmpty {
                parts.append("ignored: \(sample)")
            } else if !sample.isEmpty {
                let suffix = count > 2 ? ", …" : ""
                parts.append("\(count) ignored (\(sample)\(suffix))")
            } else {
                parts.append("ignored files")
            }

        case .unpushed:
            if item.isDetached {
                parts.append("detached")
            }
            if item.unpushedCommitCount > 0 {
                parts.append("\(item.unpushedCommitCount) unpushed")
            } else {
                parts.append("unpushed")
            }

        case .dirtyLocked:
            if item.dirtyCount > 0 {
                parts.append("\(item.dirtyCount) dirty")
            }
            if item.isLocked {
                if let reason = item.lockReason, !reason.isEmpty, item.dirtyCount == 0 {
                    parts.append("locked (\(reason))")
                } else {
                    parts.append("locked")
                }
            }
        }

        if let idle = idleText(since: item.lastModified, now: now) {
            parts.append(idle)
        }

        return parts.joined(separator: " · ")
    }

    static func idleText(since date: Date?, now: Date = Date()) -> String? {
        guard let date else { return nil }
        let seconds = max(0, now.timeIntervalSince(date))
        let days = Int(seconds / 86_400)
        if days >= 1 {
            return "idle \(days) d"
        }
        let hours = Int(seconds / 3_600)
        if hours >= 1 {
            return "idle \(hours) h"
        }
        let minutes = Int(seconds / 60)
        if minutes >= 1 {
            return "idle \(minutes) m"
        }
        return "active"
    }
}
