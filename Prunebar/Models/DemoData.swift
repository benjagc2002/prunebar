import Foundation

/// Fake repos with fake paths, used by `-demo YES` and by the snapshot exporter. Nothing here touches the disk.
enum DemoData {
    static let freeDiskBytes: Int64 = 142_400_000_000
    static let volumeTotalBytes: Int64 = 494_400_000_000

    private static let day: TimeInterval = 86_400

    private static func item(
        repo: String,
        name: String,
        safety: SafetyClass,
        size: Int64,
        idleDays: Double,
        now: Date,
        branch: String? = nil,
        locked: String? = nil,
        dirty: Int = 0,
        unpushed: Int = 0,
        regenerable: [String] = [],
        valuable: [String] = []
    ) -> WorktreeItem {
        let repoPath = "~/code/\(repo)"
        let path = "\(repoPath)/.claude/worktrees/\(name.replacingOccurrences(of: "/", with: "-"))"
        return WorktreeItem(
            id: path,
            path: path,
            displayName: name,
            repoPath: repoPath,
            repoName: repo,
            branch: branch ?? name,
            headCommit: String(UUID().uuidString.prefix(10)).lowercased(),
            isDetached: false,
            isLocked: locked != nil,
            lockReason: locked,
            isPrunable: false,
            prunableReason: nil,
            dirtyCount: dirty,
            isMergedIntoDefault: safety == .safe || safety == .review,
            isPushedToRemote: safety == .safe || safety == .review,
            unpushedCommitCount: unpushed,
            regenerableIgnoredPaths: regenerable,
            valuableIgnoredPaths: valuable,
            sizeBytes: size,
            lastModified: now.addingTimeInterval(-idleDays * day),
            safety: safety
        )
    }

    static func sampleRepos(now: Date = Date()) -> [RepoGroup] {
        let lumen: [WorktreeItem] = [
            item(repo: "lumen", name: "agent-7f3c21", safety: .safe, size: 1_600_000_000, idleDays: 19, now: now,
                 regenerable: ["node_modules/", ".next/"]),
            item(repo: "lumen", name: "wt-onboarding-v2", safety: .safe, size: 587_000_000, idleDays: 54, now: now,
                 regenerable: ["build/"]),
            item(repo: "lumen", name: "wt-env-migration", safety: .review, size: 740_000_000, idleDays: 12, now: now,
                 valuable: [".env.local", "config/secrets.json"]),
            item(repo: "lumen", name: "wt-paywall-fix", safety: .unpushed, size: 312_000_000, idleDays: 4, now: now,
                 unpushed: 3),
            item(repo: "lumen", name: "wt-redesign", safety: .dirtyLocked, size: 428_000_000, idleDays: 1, now: now,
                 locked: "active agent session", dirty: 6, unpushed: 2),
        ]
        let fjord: [WorktreeItem] = [
            item(repo: "fjord", name: "feat/x86-release", safety: .safe, size: 1_100_000_000, idleDays: 31, now: now,
                 regenerable: ["target/"]),
            item(repo: "fjord", name: "spike/ring-buffer", safety: .unpushed, size: 890_000_000, idleDays: 7, now: now,
                 unpushed: 5),
        ]

        return [
            RepoGroup(id: "~/code/lumen", repoPath: "~/code/lumen", repoName: "lumen",
                      defaultBranch: "refs/remotes/origin/main", worktrees: lumen),
            RepoGroup(id: "~/code/fjord", repoPath: "~/code/fjord", repoName: "fjord",
                      defaultBranch: "refs/remotes/origin/main", worktrees: fjord),
        ]
    }
}
