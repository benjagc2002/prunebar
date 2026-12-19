import Foundation

enum SafetyClass: String, Codable, Sendable, CaseIterable {
    case safe
    case review
    case unpushed
    case dirtyLocked = "dirty_locked"

    var label: String {
        switch self {
        case .safe: "Safe"
        case .review: "Review"
        case .unpushed: "Unpushed"
        case .dirtyLocked: "Dirty / Locked"
        }
    }

    /// Short enough for a legend chip.
    var shortLabel: String {
        switch self {
        case .safe: "Safe"
        case .review: "Review"
        case .unpushed: "Unpushed"
        case .dirtyLocked: "Dirty"
        }
    }

    var detailedLabel: String {
        switch self {
        case .safe: "Safe to remove — clean and merged or pushed"
        case .review: "Review before removing — contains non-regenerable ignored files"
        case .unpushed: "Unpushed commits — push before removing"
        case .dirtyLocked: "Protected — has uncommitted changes or is locked"
        }
    }
}

struct PorcelainWorktree: Equatable, Sendable {
    let path: String
    let headCommit: String?
    let branchRef: String?
    let isDetached: Bool
    let isBare: Bool
    let isLocked: Bool
    let lockReason: String?
    let isPrunable: Bool
    let prunableReason: String?

    var branchName: String? {
        guard let branchRef else { return nil }
        let prefix = "refs/heads/"
        if branchRef.hasPrefix(prefix) {
            return String(branchRef.dropFirst(prefix.count))
        }
        return branchRef
    }
}

struct GitStatusSummary: Equatable, Sendable {
    let dirtyCount: Int
    let dirtyPaths: [String]
    let regenerableIgnoredPaths: [String]
    let valuableIgnoredPaths: [String]

    static let clean = GitStatusSummary(
        dirtyCount: 0,
        dirtyPaths: [],
        regenerableIgnoredPaths: [],
        valuableIgnoredPaths: []
    )

    var isClean: Bool { dirtyCount == 0 }
    var hasRegenerableIgnoredFiles: Bool { !regenerableIgnoredPaths.isEmpty }
    var hasValuableIgnoredFiles: Bool { !valuableIgnoredPaths.isEmpty }
}

struct ClassificationSignals: Equatable, Sendable {
    var dirtyCount: Int = 0
    var isLocked: Bool = false
    var lockReason: String? = nil
    var isDetached: Bool = false
    var isPrunable: Bool = false
    var prunableReason: String? = nil
    var isMergedIntoDefault: Bool = false
    var isPushedToRemote: Bool = false
    var isReachableFromRemote: Bool = false
    var unpushedCommitCount: Int = 0
    var regenerableIgnoredPaths: [String] = []
    var valuableIgnoredPaths: [String] = []
}

struct WorktreeItem: Identifiable, Equatable, Codable, Sendable {
    let id: String
    let path: String
    let displayName: String
    let repoPath: String
    let repoName: String
    let branch: String?
    let headCommit: String?
    let isDetached: Bool
    let isLocked: Bool
    let lockReason: String?
    let isPrunable: Bool
    let prunableReason: String?
    let dirtyCount: Int
    let isMergedIntoDefault: Bool
    let isPushedToRemote: Bool
    let unpushedCommitCount: Int
    let regenerableIgnoredPaths: [String]
    let valuableIgnoredPaths: [String]
    var sizeBytes: Int64
    let lastModified: Date?
    let safety: SafetyClass

    var hasRegenerableIgnoredFiles: Bool {
        !regenerableIgnoredPaths.isEmpty
    }

    var hasValuableIgnoredFiles: Bool {
        !valuableIgnoredPaths.isEmpty
    }

    var canPush: Bool {
        safety == .unpushed && !isDetached && branch != nil
    }

    func reasonLine(now: Date = Date()) -> String {
        WorktreeClassifier.reasonLine(for: self, now: now)
    }
}

struct RepoGroup: Identifiable, Equatable, Codable, Sendable {
    let id: String
    let repoPath: String
    let repoName: String
    let defaultBranch: String?
    let worktrees: [WorktreeItem]

    var totalSizeBytes: Int64 {
        worktrees.reduce(0) { $0 + $1.sizeBytes }
    }

    var reclaimableSizeBytes: Int64 {
        worktrees.filter { $0.safety == .safe }.reduce(0) { $0 + $1.sizeBytes }
    }

    var safeCount: Int {
        worktrees.count { $0.safety == .safe }
    }
}

struct ScanResult: Equatable, Codable, Sendable {
    let scannedRoots: [String]
    let depth: Int
    let scannedAt: Date
    let repos: [RepoGroup]

    static let empty = ScanResult(scannedRoots: [], depth: 3, scannedAt: Date(), repos: [])

    var allWorktrees: [WorktreeItem] {
        repos.flatMap(\.worktrees)
    }

    var safeWorktrees: [WorktreeItem] {
        allWorktrees.filter { $0.safety == .safe }
    }

    var reclaimableBytes: Int64 {
        safeWorktrees.reduce(0) { $0 + $1.sizeBytes }
    }

    var totalWorktreeBytes: Int64 {
        allWorktrees.reduce(0) { $0 + $1.sizeBytes }
    }

    var countsByClass: [SafetyClass: Int] {
        var counts: [SafetyClass: Int] = [:]
        for safety in SafetyClass.allCases {
            counts[safety] = 0
        }
        for item in allWorktrees {
            counts[item.safety, default: 0] += 1
        }
        return counts
    }
}

struct ScanDumpPayload: Codable, Sendable {
    struct Summary: Codable, Sendable {
        let repoCount: Int
        let worktreeCount: Int
        let countsByClass: [String: Int]
        let reclaimableBytes: Int64
        let reclaimableFormatted: String
        let totalWorktreeBytes: Int64
        let totalWorktreeFormatted: String
    }

    let scannedRoots: [String]
    let depth: Int
    let scannedAt: Date
    let summary: Summary
    let repos: [RepoGroup]

    init(from result: ScanResult) {
        self.scannedRoots = result.scannedRoots
        self.depth = result.depth
        self.scannedAt = result.scannedAt
        let rawCounts = result.countsByClass
        var stringCounts: [String: Int] = [:]
        for safety in SafetyClass.allCases {
            stringCounts[safety.rawValue] = rawCounts[safety] ?? 0
        }
        self.summary = Summary(
            repoCount: result.repos.count,
            worktreeCount: result.allWorktrees.count,
            countsByClass: stringCounts,
            reclaimableBytes: result.reclaimableBytes,
            reclaimableFormatted: ByteFormatter.format(result.reclaimableBytes),
            totalWorktreeBytes: result.totalWorktreeBytes,
            totalWorktreeFormatted: ByteFormatter.format(result.totalWorktreeBytes)
        )
        self.repos = result.repos
    }
}
