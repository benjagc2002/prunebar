import Foundation

enum PorcelainParser {
    /// Parses `git worktree list --porcelain` output into structured worktree entries.
    static func parseWorktrees(_ output: String) -> [PorcelainWorktree] {
        let normalized = output.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = normalized.split(separator: "\n", omittingEmptySubsequences: false)

        var results: [PorcelainWorktree] = []

        var currentPath: String?
        var headCommit: String?
        var branchRef: String?
        var isDetached = false
        var isBare = false
        var isLocked = false
        var lockReason: String?
        var isPrunable = false
        var prunableReason: String?

        func flush() {
            guard let path = currentPath, !path.isEmpty else { return }
            results.append(
                PorcelainWorktree(
                    path: path,
                    headCommit: headCommit,
                    branchRef: branchRef,
                    isDetached: isDetached,
                    isBare: isBare,
                    isLocked: isLocked,
                    lockReason: lockReason,
                    isPrunable: isPrunable,
                    prunableReason: prunableReason
                )
            )
            currentPath = nil
            headCommit = nil
            branchRef = nil
            isDetached = false
            isBare = false
            isLocked = false
            lockReason = nil
            isPrunable = false
            prunableReason = nil
        }

        for rawLine in lines {
            let line = String(rawLine)
            if line.trimmingCharacters(in: .whitespaces).isEmpty {
                flush()
                continue
            }

            if line.hasPrefix("worktree ") {
                if currentPath != nil {
                    flush()
                }
                currentPath = String(line.dropFirst("worktree ".count))
            } else if line.hasPrefix("HEAD ") {
                headCommit = String(line.dropFirst("HEAD ".count))
            } else if line.hasPrefix("branch ") {
                branchRef = String(line.dropFirst("branch ".count))
            } else if line == "detached" {
                isDetached = true
            } else if line == "bare" {
                isBare = true
            } else if line == "locked" {
                isLocked = true
                lockReason = nil
            } else if line.hasPrefix("locked ") {
                isLocked = true
                let reason = String(line.dropFirst("locked ".count)).trimmingCharacters(in: .whitespaces)
                lockReason = reason.isEmpty ? nil : reason
            } else if line == "prunable" {
                isPrunable = true
                prunableReason = nil
            } else if line.hasPrefix("prunable ") {
                isPrunable = true
                let reason = String(line.dropFirst("prunable ".count)).trimmingCharacters(in: .whitespaces)
                prunableReason = reason.isEmpty ? nil : reason
            }
        }

        flush()
        return results
    }

    /// Returns only linked worktrees, skipping the primary worktree (first entry) and any bare entries.
    static func linkedWorktrees(from output: String) -> [PorcelainWorktree] {
        let all = parseWorktrees(output)
        guard all.count > 1 else { return [] }
        return all.dropFirst().filter { !$0.isBare }
    }
}
