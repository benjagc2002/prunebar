import Foundation

enum DemoData {
    static let freeDiskBytes: Int64 = 142_400_000_000

    static func sampleRepos(now: Date = Date()) -> [RepoGroup] {
        let day: TimeInterval = 86_400

        let myAppWorktrees: [WorktreeItem] = [
            WorktreeItem(
                id: "~/Developer/my-app/.claude/worktrees/agent-7f3c21",
                path: "~/Developer/my-app/.claude/worktrees/agent-7f3c21",
                displayName: "agent-7f3c21",
                repoPath: "~/Developer/my-app",
                repoName: "my-app",
                branch: "agent-7f3c21",
                headCommit: "7f3c21a9b0",
                isDetached: false,
                isLocked: false,
                lockReason: nil,
                isPrunable: false,
                prunableReason: nil,
                dirtyCount: 0,
                isMergedIntoDefault: true,
                isPushedToRemote: true,
                unpushedCommitCount: 0,
                regenerableIgnoredPaths: ["node_modules/", ".next/"],
                valuableIgnoredPaths: [],
                sizeBytes: 1_600_000_000,
                lastModified: now.addingTimeInterval(-19 * day),
                safety: .safe
            ),
            WorktreeItem(
                id: "~/Developer/my-app/.claude/worktrees/wt-onboarding-v2",
                path: "~/Developer/my-app/.claude/worktrees/wt-onboarding-v2",
                displayName: "wt-onboarding-v2",
                repoPath: "~/Developer/my-app",
                repoName: "my-app",
                branch: "wt-onboarding-v2",
                headCommit: "a41d8c2e11",
                isDetached: false,
                isLocked: false,
                lockReason: nil,
                isPrunable: false,
                prunableReason: nil,
                dirtyCount: 0,
                isMergedIntoDefault: true,
                isPushedToRemote: true,
                unpushedCommitCount: 0,
                regenerableIgnoredPaths: ["build/"],
                valuableIgnoredPaths: [],
                sizeBytes: 587_000_000,
                lastModified: now.addingTimeInterval(-54 * day),
                safety: .safe
            ),
            WorktreeItem(
                id: "~/Developer/my-app/.claude/worktrees/wt-redesign",
                path: "~/Developer/my-app/.claude/worktrees/wt-redesign",
                displayName: "wt-redesign",
                repoPath: "~/Developer/my-app",
                repoName: "my-app",
                branch: "wt-redesign",
                headCommit: "e91c50b33f",
                isDetached: false,
                isLocked: true,
                lockReason: "active agent session",
                isPrunable: false,
                prunableReason: nil,
                dirtyCount: 6,
                isMergedIntoDefault: false,
                isPushedToRemote: false,
                unpushedCommitCount: 2,
                regenerableIgnoredPaths: [],
                valuableIgnoredPaths: [],
                sizeBytes: 428_000_000,
                lastModified: now.addingTimeInterval(-1 * day),
                safety: .dirtyLocked
            ),
            WorktreeItem(
                id: "~/Developer/my-app/.claude/worktrees/wt-paywall-fix",
                path: "~/Developer/my-app/.claude/worktrees/wt-paywall-fix",
                displayName: "wt-paywall-fix",
                repoPath: "~/Developer/my-app",
                repoName: "my-app",
                branch: "wt-paywall-fix",
                headCommit: "c8824f1a09",
                isDetached: false,
                isLocked: false,
                lockReason: nil,
                isPrunable: false,
                prunableReason: nil,
                dirtyCount: 0,
                isMergedIntoDefault: false,
                isPushedToRemote: false,
                unpushedCommitCount: 3,
                regenerableIgnoredPaths: [],
                valuableIgnoredPaths: [],
                sizeBytes: 312_000_000,
                lastModified: now.addingTimeInterval(-4 * day),
                safety: .unpushed
            ),
        ]

        let tierdropWorktrees: [WorktreeItem] = [
            WorktreeItem(
                id: "~/Developer/tierdrop/.claude/worktrees/feat-x86-release",
                path: "~/Developer/tierdrop/.claude/worktrees/feat-x86-release",
                displayName: "feat/x86-release",
                repoPath: "~/Developer/tierdrop",
                repoName: "tierdrop",
                branch: "feat/x86-release",
                headCommit: "9b120e7d44",
                isDetached: false,
                isLocked: false,
                lockReason: nil,
                isPrunable: false,
                prunableReason: nil,
                dirtyCount: 0,
                isMergedIntoDefault: true,
                isPushedToRemote: true,
                unpushedCommitCount: 0,
                regenerableIgnoredPaths: ["target/"],
                valuableIgnoredPaths: [],
                sizeBytes: 1_100_000_000,
                lastModified: now.addingTimeInterval(-31 * day),
                safety: .safe
            ),
        ]

        return [
            RepoGroup(
                id: "~/Developer/my-app",
                repoPath: "~/Developer/my-app",
                repoName: "my-app",
                defaultBranch: "refs/remotes/origin/main",
                worktrees: myAppWorktrees
            ),
            RepoGroup(
                id: "~/Developer/tierdrop",
                repoPath: "~/Developer/tierdrop",
                repoName: "tierdrop",
                defaultBranch: "refs/remotes/origin/main",
                worktrees: tierdropWorktrees
            ),
        ]
    }
}
