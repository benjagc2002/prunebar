import Foundation

enum WorktreeCleanError: Error, LocalizedError, Equatable, Sendable {
    case refusedNotSafe(path: String, safety: SafetyClass, reason: String)
    case cannotPushDetached(path: String)
    case gitFailed(String)

    var errorDescription: String? {
        switch self {
        case .refusedNotSafe(let path, let safety, let reason):
            let name = URL(fileURLWithPath: path).lastPathComponent
            return "Refused to remove \(name) (\(safety.label)): \(reason)"
        case .cannotPushDetached(let path):
            let name = URL(fileURLWithPath: path).lastPathComponent
            return "Cannot push \(name) because HEAD is detached."
        case .gitFailed(let message):
            return message
        }
    }
}

struct RemovalOutcome: Equatable, Sendable {
    let path: String
    let freedBytes: Int64
    let usedForceForRegenerableIgnored: Bool
    let prunedMissingWorktree: Bool
}

struct WorktreeRemovalFailure: Equatable, Sendable {
    let item: WorktreeItem
    let message: String
}

final class WorktreeCleaner: Sendable {
    let git: GitRunner
    let scanner: WorktreeScanner

    init(git: GitRunner = GitRunner(), scanner: WorktreeScanner? = nil) {
        self.git = git
        self.scanner = scanner ?? WorktreeScanner(git: git)
    }

    /// Safely removes a linked worktree using `git worktree remove` followed by `git worktree prune`.
    /// Never deletes branches. Never uses `--force` unless the live re-check confirms the ONLY
    /// remaining leftovers are regenerable ignored files.
    func removeWorktree(_ item: WorktreeItem) async throws -> RemovalOutcome {
        guard item.safety == .safe else {
            throw WorktreeCleanError.refusedNotSafe(
                path: item.path,
                safety: item.safety,
                reason: item.reasonLine()
            )
        }

        // Re-verify live git state right before removal to prevent TOCTOU accidents.
        guard let verified = try await scanner.inspectSingleWorktree(at: item.path, repoPath: item.repoPath) else {
            // Worktree is already gone; prune metadata just in case.
            _ = try? await git.run(["-C", item.repoPath, "worktree", "prune"])
            await scanner.sizeCache.invalidate(path: item.path)
            return RemovalOutcome(
                path: item.path,
                freedBytes: 0,
                usedForceForRegenerableIgnored: false,
                prunedMissingWorktree: true
            )
        }

        guard verified.safety == .safe, !verified.isLocked, verified.dirtyCount == 0, verified.valuableIgnoredPaths.isEmpty else {
            throw WorktreeCleanError.refusedNotSafe(
                path: verified.path,
                safety: verified.safety,
                reason: verified.reasonLine()
            )
        }

        var usedForce = false
        var prunedOnly = false

        let dirExists: Bool = {
            var isDir: ObjCBool = false
            return FileManager.default.fileExists(atPath: verified.path, isDirectory: &isDir) && isDir.boolValue
        }()

        if verified.isPrunable || !dirExists {
            prunedOnly = true
        } else {
            let removeRes = try await git.run(["-C", verified.repoPath, "worktree", "remove", verified.path])
            if !removeRes.succeeded {
                // Only allow --force when verified clean, unlocked, no valuable ignored files,
                // and regenerable ignored files exist.
                if verified.hasRegenerableIgnoredFiles && verified.valuableIgnoredPaths.isEmpty && !verified.isLocked && verified.dirtyCount == 0 {
                    let forceRes = try await git.run(["-C", verified.repoPath, "worktree", "remove", "--force", verified.path])
                    if !forceRes.succeeded {
                        let msg = forceRes.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                        throw WorktreeCleanError.gitFailed(msg.isEmpty ? "git worktree remove --force failed" : msg)
                    }
                    usedForce = true
                } else {
                    let msg = removeRes.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
                    throw WorktreeCleanError.gitFailed(msg.isEmpty ? "git worktree remove failed" : msg)
                }
            }
        }

        let pruneRes = try await git.run(["-C", verified.repoPath, "worktree", "prune"])
        if !pruneRes.succeeded {
            let msg = pruneRes.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw WorktreeCleanError.gitFailed(msg.isEmpty ? "git worktree prune failed" : msg)
        }

        await scanner.sizeCache.invalidate(path: verified.path)

        return RemovalOutcome(
            path: verified.path,
            freedBytes: prunedOnly ? 0 : item.sizeBytes,
            usedForceForRegenerableIgnored: usedForce,
            prunedMissingWorktree: prunedOnly
        )
    }

    func removeSafeWorktrees(_ items: [WorktreeItem]) async -> (outcomes: [RemovalOutcome], failures: [WorktreeRemovalFailure]) {
        var outcomes: [RemovalOutcome] = []
        var failures: [WorktreeRemovalFailure] = []

        for item in items where item.safety == .safe {
            do {
                let outcome = try await removeWorktree(item)
                outcomes.append(outcome)
            } catch {
                failures.append(WorktreeRemovalFailure(item: item, message: error.localizedDescription))
            }
        }

        return (outcomes, failures)
    }

    /// Pushes an unpushed branch with `git push -u origin <branch>`.
    func pushWorktree(_ item: WorktreeItem) async throws {
        guard !item.isDetached, let branch = item.branch, !branch.isEmpty else {
            throw WorktreeCleanError.cannotPushDetached(path: item.path)
        }

        let result = try await git.run(["-C", item.path, "push", "-u", "origin", branch])
        guard result.succeeded else {
            let msg = result.stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            throw WorktreeCleanError.gitFailed(msg.isEmpty ? "git push failed with exit code \(result.exitCode)" : msg)
        }
    }
}
