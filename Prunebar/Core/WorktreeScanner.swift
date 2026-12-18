import Foundation

final class WorktreeScanner: Sendable {
    private static let skippedDirectoryNames: Set<String> = [
        ".git",
        "node_modules",
        "Pods",
        "DerivedData",
        "build",
        ".build",
        ".dart_tool",
        "target",
        ".next",
        "dist",
        "__pycache__",
        "Carthage",
        ".venv",
        "venv",
        ".Trash",
        ".claude",
        ".codex",
        ".cursor",
        ".conductor",
        ".swiftpm",
        "xcuserdata",
    ]

    let git: GitRunner
    let sizeCache: DiskUsageCache

    init(git: GitRunner = GitRunner(), sizeCache: DiskUsageCache = DiskUsageCache()) {
        self.git = git
        self.sizeCache = sizeCache
    }

    /// Discovers main git repositories (directories containing a `.git` directory, not a `.git` file)
    /// under `roots` up to `maxDepth`.
    func discoverMainRepos(roots: [String], maxDepth: Int) async -> [String] {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let repos = Self.discoverMainReposSynchronously(roots: roots, maxDepth: maxDepth)
                continuation.resume(returning: repos)
            }
        }
    }

    static func discoverMainReposSynchronously(roots: [String], maxDepth: Int) -> [String] {
        let fm = FileManager()
        let clampedDepth = max(0, maxDepth)
        var discovered: [String] = []
        var seenCanonical: Set<String> = []
        var visitedDirs: Set<String> = []

        func visit(directory: URL, currentDepth: Int) {
            let canonical = directory.resolvingSymlinksInPath().standardizedFileURL.path
            guard visitedDirs.insert(canonical).inserted else { return }

            let gitPath = directory.appendingPathComponent(".git").path
            var isGitDir: ObjCBool = false
            if fm.fileExists(atPath: gitPath, isDirectory: &isGitDir), isGitDir.boolValue {
                if seenCanonical.insert(canonical).inserted {
                    discovered.append(canonical)
                }
            }

            guard currentDepth < clampedDepth else { return }

            guard let children = try? fm.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey],
                options: [.skipsHiddenFiles]
            ) else {
                return
            }

            for child in children {
                let name = child.lastPathComponent
                if skippedDirectoryNames.contains(name) {
                    continue
                }
                if name.hasSuffix(".xcodeproj") || name.hasSuffix(".xcworkspace") || name.hasSuffix(".app") || name.hasSuffix(".framework") {
                    continue
                }
                guard let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]) else {
                    continue
                }
                if values.isSymbolicLink == true || values.isDirectory != true {
                    continue
                }
                visit(directory: child, currentDepth: currentDepth + 1)
            }
        }

        for rawRoot in roots {
            let expanded = ScanSettings.expandTilde(rawRoot)
            var isDir: ObjCBool = false
            guard fm.fileExists(atPath: expanded, isDirectory: &isDir), isDir.boolValue else {
                continue
            }
            visit(directory: URL(fileURLWithPath: expanded, isDirectory: true), currentDepth: 0)
        }

        return discovered.sorted()
    }

    /// Scans all configured roots and returns repos with linked worktrees, classified and sorted by size descending.
    func scan(
        roots: [String],
        maxDepth: Int,
        forceSizeRefresh: Bool = false
    ) async throws -> ScanResult {
        let repoPaths = await discoverMainRepos(roots: roots, maxDepth: maxDepth)
        let scannedAt = Date()

        let maxConcurrentRepos = 6
        var repoGroups: [RepoGroup] = []

        try await withThrowingTaskGroup(of: RepoGroup?.self) { group in
            var iterator = repoPaths.makeIterator()

            for _ in 0 ..< min(maxConcurrentRepos, repoPaths.count) {
                if let repoPath = iterator.next() {
                    group.addTask { [self] in
                        try await scanRepo(at: repoPath, forceSizeRefresh: forceSizeRefresh)
                    }
                }
            }

            for try await maybeGroup in group {
                if let repoGroup = maybeGroup, !repoGroup.worktrees.isEmpty {
                    repoGroups.append(repoGroup)
                }
                if let nextPath = iterator.next() {
                    group.addTask { [self] in
                        try await scanRepo(at: nextPath, forceSizeRefresh: forceSizeRefresh)
                    }
                }
            }
        }

        // Deduplicate worktrees across repos if needed and sort by total size desc.
        var seenWorktreePaths: Set<String> = []
        var deduplicatedGroups: [RepoGroup] = []
        for group in repoGroups {
            let uniqueWorktrees = group.worktrees
                .filter { seenWorktreePaths.insert($0.id).inserted }
                .sorted { lhs, rhs in
                    if lhs.sizeBytes != rhs.sizeBytes {
                        return lhs.sizeBytes > rhs.sizeBytes
                    }
                    return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
                }
            if !uniqueWorktrees.isEmpty {
                deduplicatedGroups.append(
                    RepoGroup(
                        id: group.id,
                        repoPath: group.repoPath,
                        repoName: group.repoName,
                        defaultBranch: group.defaultBranch,
                        worktrees: uniqueWorktrees
                    )
                )
            }
        }

        deduplicatedGroups.sort { lhs, rhs in
            if lhs.totalSizeBytes != rhs.totalSizeBytes {
                return lhs.totalSizeBytes > rhs.totalSizeBytes
            }
            return lhs.repoName.localizedCaseInsensitiveCompare(rhs.repoName) == .orderedAscending
        }

        return ScanResult(
            scannedRoots: roots,
            depth: maxDepth,
            scannedAt: scannedAt,
            repos: deduplicatedGroups
        )
    }

    /// Scans a single main repository and inspects all its linked worktrees.
    func scanRepo(at repoPath: String, forceSizeRefresh: Bool = false) async throws -> RepoGroup? {
        let listResult = try await git.run(["-C", repoPath, "worktree", "list", "--porcelain"])
        guard listResult.succeeded else { return nil }

        let linked = PorcelainParser.linkedWorktrees(from: listResult.stdout)
        guard !linked.isEmpty else { return nil }

        let defaultBranch = await resolveDefaultBranchRef(repoPath: repoPath)
        let hasRemotes = await repoHasRemotes(repoPath: repoPath)
        let repoName = URL(fileURLWithPath: repoPath).lastPathComponent

        let maxConcurrentWorktrees = 4
        var items: [WorktreeItem] = []

        try await withThrowingTaskGroup(of: WorktreeItem.self) { group in
            var iterator = linked.makeIterator()

            for _ in 0 ..< min(maxConcurrentWorktrees, linked.count) {
                if let wt = iterator.next() {
                    group.addTask { [self] in
                        try await inspectWorktree(
                            wt,
                            repoPath: repoPath,
                            repoName: repoName,
                            defaultBranchRef: defaultBranch,
                            hasRemotes: hasRemotes,
                            forceSizeRefresh: forceSizeRefresh
                        )
                    }
                }
            }

            for try await item in group {
                items.append(item)
                if let next = iterator.next() {
                    group.addTask { [self] in
                        try await inspectWorktree(
                            next,
                            repoPath: repoPath,
                            repoName: repoName,
                            defaultBranchRef: defaultBranch,
                            hasRemotes: hasRemotes,
                            forceSizeRefresh: forceSizeRefresh
                        )
                    }
                }
            }
        }

        items.sort { lhs, rhs in
            if lhs.sizeBytes != rhs.sizeBytes {
                return lhs.sizeBytes > rhs.sizeBytes
            }
            return lhs.displayName.localizedCaseInsensitiveCompare(rhs.displayName) == .orderedAscending
        }

        return RepoGroup(
            id: repoPath,
            repoPath: repoPath,
            repoName: repoName,
            defaultBranch: defaultBranch,
            worktrees: items
        )
    }

    /// Re-inspects a single worktree live on disk (used before deletion to prevent TOCTOU races).
    func inspectSingleWorktree(at worktreePath: String, repoPath: String) async throws -> WorktreeItem? {
        let listResult = try await git.run(["-C", repoPath, "worktree", "list", "--porcelain"])
        guard listResult.succeeded else { return nil }

        let targetCanonical = URL(fileURLWithPath: worktreePath).resolvingSymlinksInPath().standardizedFileURL.path
        let linked = PorcelainParser.linkedWorktrees(from: listResult.stdout)
        guard let entry = linked.first(where: {
            URL(fileURLWithPath: $0.path).resolvingSymlinksInPath().standardizedFileURL.path == targetCanonical
        }) else {
            return nil
        }

        let defaultBranch = await resolveDefaultBranchRef(repoPath: repoPath)
        let hasRemotes = await repoHasRemotes(repoPath: repoPath)
        let repoName = URL(fileURLWithPath: repoPath).lastPathComponent

        return try await inspectWorktree(
            entry,
            repoPath: repoPath,
            repoName: repoName,
            defaultBranchRef: defaultBranch,
            hasRemotes: hasRemotes,
            forceSizeRefresh: false
        )
    }

    /// Resolves the repo's default branch reference:
    /// 1. `refs/remotes/origin/HEAD`
    /// 2. `refs/remotes/origin/main`
    /// 3. `refs/remotes/origin/master`
    /// 4. Local-only fallback: `refs/heads/main`, `refs/heads/master`, or main worktree's HEAD branch
    func resolveDefaultBranchRef(repoPath: String) async -> String? {
        if let sym = try? await git.run(["-C", repoPath, "symbolic-ref", "--quiet", "refs/remotes/origin/HEAD"]),
           sym.succeeded
        {
            let ref = sym.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            if !ref.isEmpty {
                return ref
            }
        }

        let remoteFallbacks = ["refs/remotes/origin/main", "refs/remotes/origin/master"]
        for ref in remoteFallbacks {
            if let verify = try? await git.run(["-C", repoPath, "rev-parse", "--verify", "--quiet", ref]),
               verify.succeeded
            {
                return ref
            }
        }

        let localFallbacks = ["refs/heads/main", "refs/heads/master"]
        for ref in localFallbacks {
            if let verify = try? await git.run(["-C", repoPath, "rev-parse", "--verify", "--quiet", ref]),
               verify.succeeded
            {
                return ref
            }
        }

        if let headSym = try? await git.run(["-C", repoPath, "symbolic-ref", "--quiet", "HEAD"]),
           headSym.succeeded
        {
            let ref = headSym.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            if !ref.isEmpty {
                return ref
            }
        }

        return nil
    }

    private func repoHasRemotes(repoPath: String) async -> Bool {
        guard let result = try? await git.run(["-C", repoPath, "remote"]), result.succeeded else {
            return false
        }
        return !result.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func inspectWorktree(
        _ entry: PorcelainWorktree,
        repoPath: String,
        repoName: String,
        defaultBranchRef: String?,
        hasRemotes: Bool,
        forceSizeRefresh: Bool
    ) async throws -> WorktreeItem {
        let canonicalPath = URL(fileURLWithPath: entry.path).resolvingSymlinksInPath().standardizedFileURL.path
        let displayName = URL(fileURLWithPath: canonicalPath).lastPathComponent

        let directoryExists: Bool = {
            var isDir: ObjCBool = false
            return FileManager.default.fileExists(atPath: canonicalPath, isDirectory: &isDir) && isDir.boolValue
        }()

        // 1. Working tree status (uncommitted/untracked + ignored files)
        let statusSummary: GitStatusSummary
        if directoryExists && !entry.isPrunable {
            let statusResult = try await git.run([
                "-c", "core.quotePath=false",
                "-C", canonicalPath,
                "status", "--porcelain", "--ignored",
            ])
            if statusResult.succeeded {
                statusSummary = IgnoredFilesFilter.parseStatusPorcelain(statusResult.stdout)
            } else {
                // If status fails on an existing directory, conservatively treat as dirty so we never delete unexpectedly.
                statusSummary = GitStatusSummary(
                    dirtyCount: 1,
                    dirtyPaths: ["(status unavailable)"],
                    regenerableIgnoredPaths: [],
                    valuableIgnoredPaths: []
                )
            }
        } else {
            statusSummary = .clean
        }

        // 2. Branch/commit ancestry checks
        let head = entry.headCommit
        var isMergedIntoDefault = false
        var isPushedToRemote = false
        var isReachableFromRemote = false

        if let head, !head.isEmpty, !head.allSatisfy({ $0 == "0" }) {
            if let defaultBranchRef {
                if let mergeCheck = try? await git.run(["-C", repoPath, "merge-base", "--is-ancestor", head, defaultBranchRef]),
                   mergeCheck.succeeded
                {
                    isMergedIntoDefault = true
                }
            }

            if let branchName = entry.branchName {
                // Check configured upstream first
                if directoryExists && !entry.isPrunable,
                   let upstreamRes = try? await git.run([
                       "-C", canonicalPath,
                       "rev-parse", "--abbrev-ref", "--symbolic-full-name", "@{u}",
                   ]),
                   upstreamRes.succeeded
                {
                    let upstreamRef = upstreamRes.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !upstreamRef.isEmpty,
                       let check = try? await git.run(["-C", repoPath, "merge-base", "--is-ancestor", head, upstreamRef]),
                       check.succeeded
                    {
                        isPushedToRemote = true
                    }
                }

                // Fallback: check refs/remotes/origin/<branch>
                if !isPushedToRemote {
                    let originRef = "refs/remotes/origin/\(branchName)"
                    if let check = try? await git.run(["-C", repoPath, "merge-base", "--is-ancestor", head, originRef]),
                       check.succeeded
                    {
                        isPushedToRemote = true
                    }
                }
            }

            // Check whether HEAD commit is reachable from any remote-tracking branch
            if hasRemotes {
                if let remoteContains = try? await git.run(["-C", repoPath, "branch", "-r", "--contains", head]),
                   remoteContains.succeeded,
                   !remoteContains.stdout.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                {
                    isReachableFromRemote = true
                    if !entry.isDetached {
                        isPushedToRemote = true
                    }
                }
            }
        }

        // 3. Unpushed commit count (only needed when not merged and not pushed)
        var unpushedCount = 0
        if let head, !head.isEmpty, !head.allSatisfy({ $0 == "0" }) {
            let needsCount = entry.isDetached ? !isReachableFromRemote : (!isMergedIntoDefault && !isPushedToRemote)
            if needsCount {
                if hasRemotes {
                    if let countRes = try? await git.run(["-C", repoPath, "rev-list", "--count", head, "--not", "--remotes"]),
                       countRes.succeeded,
                       let count = Int(countRes.stdout.trimmingCharacters(in: .whitespacesAndNewlines))
                    {
                        unpushedCount = count
                    }
                } else if let defaultBranchRef {
                    if let countRes = try? await git.run(["-C", repoPath, "rev-list", "--count", "\(defaultBranchRef)..\(head)"]),
                       countRes.succeeded,
                       let count = Int(countRes.stdout.trimmingCharacters(in: .whitespacesAndNewlines))
                    {
                        unpushedCount = count
                    }
                }
            }
        }

        // 4. Last modified date & disk size
        let lastModified = await resolveLastModified(
            worktreePath: canonicalPath,
            repoPath: repoPath,
            headCommit: head,
            directoryExists: directoryExists && !entry.isPrunable
        )

        let sizeBytes: Int64
        if directoryExists && !entry.isPrunable {
            sizeBytes = await sizeCache.size(
                forPath: canonicalPath,
                modifiedAt: lastModified,
                forceRefresh: forceSizeRefresh
            )
        } else {
            sizeBytes = 0
        }

        let signals = ClassificationSignals(
            dirtyCount: statusSummary.dirtyCount,
            isLocked: entry.isLocked,
            lockReason: entry.lockReason,
            isDetached: entry.isDetached,
            isPrunable: entry.isPrunable,
            prunableReason: entry.prunableReason,
            isMergedIntoDefault: isMergedIntoDefault,
            isPushedToRemote: isPushedToRemote,
            isReachableFromRemote: isReachableFromRemote,
            unpushedCommitCount: unpushedCount,
            regenerableIgnoredPaths: statusSummary.regenerableIgnoredPaths,
            valuableIgnoredPaths: statusSummary.valuableIgnoredPaths
        )

        let safety = WorktreeClassifier.classify(signals)

        return WorktreeItem(
            id: canonicalPath,
            path: canonicalPath,
            displayName: displayName,
            repoPath: repoPath,
            repoName: repoName,
            branch: entry.branchName,
            headCommit: head,
            isDetached: entry.isDetached,
            isLocked: entry.isLocked,
            lockReason: entry.lockReason,
            isPrunable: entry.isPrunable,
            prunableReason: entry.prunableReason,
            dirtyCount: statusSummary.dirtyCount,
            isMergedIntoDefault: isMergedIntoDefault,
            isPushedToRemote: isPushedToRemote,
            unpushedCommitCount: unpushedCount,
            regenerableIgnoredPaths: statusSummary.regenerableIgnoredPaths,
            valuableIgnoredPaths: statusSummary.valuableIgnoredPaths,
            sizeBytes: sizeBytes,
            lastModified: lastModified,
            safety: safety
        )
    }

    private func resolveLastModified(
        worktreePath: String,
        repoPath: String,
        headCommit: String?,
        directoryExists: Bool
    ) async -> Date? {
        var candidates: [Date] = []

        if directoryExists {
            let url = URL(fileURLWithPath: worktreePath)
            if let values = try? url.resourceValues(forKeys: [.contentModificationDateKey]),
               let dirMtime = values.contentModificationDate
            {
                candidates.append(dirMtime)
            }

            if let indexRes = try? await git.run(["-C", worktreePath, "rev-parse", "--git-path", "index"]),
               indexRes.succeeded
            {
                let rawIndexPath = indexRes.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
                if !rawIndexPath.isEmpty {
                    let indexURL = rawIndexPath.hasPrefix("/")
                        ? URL(fileURLWithPath: rawIndexPath)
                        : URL(fileURLWithPath: worktreePath).appendingPathComponent(rawIndexPath)
                    if let values = try? indexURL.resourceValues(forKeys: [.contentModificationDateKey]),
                       let indexMtime = values.contentModificationDate
                    {
                        candidates.append(indexMtime)
                    }
                }
            }
        }

        if let headCommit, !headCommit.isEmpty, !headCommit.allSatisfy({ $0 == "0" }) {
            if let logRes = try? await git.run(["-C", repoPath, "log", "-1", "--format=%ct", headCommit]),
               logRes.succeeded,
               let timestamp = TimeInterval(logRes.stdout.trimmingCharacters(in: .whitespacesAndNewlines))
            {
                candidates.append(Date(timeIntervalSince1970: timestamp))
            }
        }

        return candidates.max()
    }
}
