import AppKit
import Foundation
import Observation

enum PendingConfirmation: Equatable, Identifiable, Sendable {
    case removeSingle(WorktreeItem)
    case removeAllSafe([WorktreeItem])
    case pushBranch(WorktreeItem)

    var id: String {
        switch self {
        case .removeSingle(let item): "single:\(item.id)"
        case .removeAllSafe(let items): "bulk:\(items.count)"
        case .pushBranch(let item): "push:\(item.id)"
        }
    }
}

@MainActor
@Observable
final class WorktreeStore {
    private static let appearanceModeKey = "prunebar.appearanceMode"
    private static let autoRescanIntervalSeconds: UInt64 = 30 * 60
    private static let openThrottleSeconds: TimeInterval = 60

    private let defaults: UserDefaults
    private let scanner: WorktreeScanner
    private let cleaner: WorktreeCleaner
    private var periodicTask: Task<Void, Never>?

    let isDemoMode: Bool

    var appearanceMode: AppearanceMode {
        didSet {
            defaults.set(appearanceMode.rawValue, forKey: Self.appearanceModeKey)
        }
    }

    var settings: ScanSettings {
        didSet {
            guard !isDemoMode else { return }
            settings.save(to: defaults)
        }
    }

    var repos: [RepoGroup] = []
    var isScanning: Bool = false
    var isPerformingAction: Bool = false
    var activeWorktreeID: String?
    var lastScanned: Date?
    var freeDiskBytes: Int64?
    var volumeTotalBytes: Int64?
    var statusBanner: String?
    var errorMessage: String?
    var pendingConfirmation: PendingConfirmation?

    /// Called after a successful prune with what was freed (drives the "freed" island).
    @ObservationIgnored var onFreed: (@MainActor (FreedSummary) -> Void)?

    init(
        defaults: UserDefaults = .standard,
        isDemoMode: Bool? = nil,
        startBackgroundTimer: Bool = true
    ) {
        self.defaults = defaults
        let git = GitRunner()
        let scanner = WorktreeScanner(git: git)
        self.scanner = scanner
        self.cleaner = WorktreeCleaner(git: git, scanner: scanner)

        let demo = isDemoMode ?? UserDefaults.standard.bool(forKey: "demo")
        self.isDemoMode = demo

        if let savedAppearance = defaults.string(forKey: Self.appearanceModeKey),
           let parsed = AppearanceMode(rawValue: savedAppearance)
        {
            self.appearanceMode = parsed
        } else {
            self.appearanceMode = .automatic
        }

        if demo {
            self.settings = ScanSettings(roots: ["~/code"], depth: ScanSettings.defaultDepth)
            self.repos = DemoData.sampleRepos()
            self.freeDiskBytes = DemoData.freeDiskBytes
            self.volumeTotalBytes = DemoData.volumeTotalBytes
            self.lastScanned = Date()
        } else {
            self.settings = ScanSettings.load(from: defaults)
            self.freeDiskBytes = DiskUsageCalculator.volumeAvailableCapacityForImportantUsage()
            self.volumeTotalBytes = DiskUsageCalculator.volumeTotalCapacity()
            if startBackgroundTimer {
                startPeriodicScanning()
                Task { await refresh(forceSizeRefresh: false) }
            }
        }
    }

    var allWorktrees: [WorktreeItem] {
        repos.flatMap(\.worktrees)
    }

    var safeWorktrees: [WorktreeItem] {
        allWorktrees.filter { $0.safety == .safe }
    }

    var reclaimableBytes: Int64 {
        safeWorktrees.reduce(0) { $0 + $1.sizeBytes }
    }

    var breakdown: DiskBreakdown {
        DiskBreakdown(items: allWorktrees)
    }

    /// What the screen-edge shape reads.
    var edgeSummary: EdgeSummary {
        EdgeSummary(breakdown: breakdown, freeBytes: freeDiskBytes, volumeBytes: volumeTotalBytes)
    }

    /// `safeFraction` is the share of worktree disk usage that is safe to free; nil (plain glyph) when nothing is.
    var menuBarSummary: (safeFraction: Double?, title: String?) {
        let bytes = reclaimableBytes
        guard bytes > 0 else { return (nil, nil) }
        return (breakdown.safeFraction, ByteFormatter.format(bytes))
    }

    func rescanIfStale() {
        guard !isDemoMode, !isScanning, !isPerformingAction else { return }
        if let lastScanned, Date().timeIntervalSince(lastScanned) < Self.openThrottleSeconds {
            freeDiskBytes = DiskUsageCalculator.volumeAvailableCapacityForImportantUsage()
            return
        }
        Task { await refresh(forceSizeRefresh: false) }
    }

    func refresh(forceSizeRefresh: Bool = true) async {
        guard !isScanning else { return }

        if isDemoMode {
            isScanning = true
            try? await Task.sleep(for: .milliseconds(200))
            repos = DemoData.sampleRepos()
            freeDiskBytes = DemoData.freeDiskBytes
            lastScanned = Date()
            statusBanner = nil
            errorMessage = nil
            isScanning = false
            return
        }

        isScanning = true
        errorMessage = nil
        defer { isScanning = false }

        do {
            let result = try await scanner.scan(
                roots: settings.roots,
                maxDepth: settings.depth,
                forceSizeRefresh: forceSizeRefresh
            )
            repos = result.repos
            lastScanned = result.scannedAt
            freeDiskBytes = DiskUsageCalculator.volumeAvailableCapacityForImportantUsage()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func addRootFolder(_ path: String) {
        let updated = ScanSettings(roots: settings.roots + [path], depth: settings.depth)
        settings = updated
        if !isDemoMode {
            Task { await refresh(forceSizeRefresh: false) }
        }
    }

    func removeRootFolder(_ path: String) {
        let updatedRoots = settings.roots.filter { $0 != path }
        settings = ScanSettings(roots: updatedRoots, depth: settings.depth)
        if !isDemoMode {
            Task { await refresh(forceSizeRefresh: false) }
        }
    }

    func resetDefaultRoots() {
        let defaultsList = ScanSettings.defaultRoots()
        settings = ScanSettings(roots: defaultsList, depth: ScanSettings.defaultDepth)
        if !isDemoMode {
            Task { await refresh(forceSizeRefresh: false) }
        }
    }

    func updateDepth(_ newDepth: Int) {
        settings = ScanSettings(roots: settings.roots, depth: newDepth)
        if !isDemoMode {
            Task { await refresh(forceSizeRefresh: false) }
        }
    }

    func requestClean(_ item: WorktreeItem) {
        guard item.safety == .safe else { return }
        pendingConfirmation = .removeSingle(item)
    }

    func requestCleanAllSafe() {
        let targets = safeWorktrees
        guard !targets.isEmpty else { return }
        pendingConfirmation = .removeAllSafe(targets)
    }

    func requestPush(_ item: WorktreeItem) {
        guard item.canPush else { return }
        pendingConfirmation = .pushBranch(item)
    }

    func cancelConfirmation() {
        pendingConfirmation = nil
    }

    func executeConfirmedAction() async {
        guard let action = pendingConfirmation else { return }
        pendingConfirmation = nil
        errorMessage = nil
        statusBanner = nil
        isPerformingAction = true
        defer {
            isPerformingAction = false
            activeWorktreeID = nil
        }

        switch action {
        case .removeSingle(let item):
            activeWorktreeID = item.id
            if isDemoMode {
                removeDemoWorktrees(ids: [item.id])
                statusBanner = "Pruned \(item.displayName) (\(ByteFormatter.format(item.sizeBytes)) freed)"
                onFreed?(FreedSummary(bytes: item.sizeBytes, worktreeCount: 1))
                return
            }
            do {
                let outcome = try await cleaner.removeWorktree(item)
                if outcome.usedForceForRegenerableIgnored {
                    statusBanner = "Pruned \(item.displayName) (\(ByteFormatter.format(outcome.freedBytes)) freed; --force used for regenerable caches)"
                } else {
                    statusBanner = "Pruned \(item.displayName) (\(ByteFormatter.format(outcome.freedBytes)) freed)"
                }
                onFreed?(FreedSummary(bytes: outcome.freedBytes, worktreeCount: 1))
                await refresh(forceSizeRefresh: false)
            } catch {
                errorMessage = error.localizedDescription
            }

        case .removeAllSafe(let items):
            if isDemoMode {
                let total = items.reduce(Int64(0)) { $0 + $1.sizeBytes }
                removeDemoWorktrees(ids: Set(items.map(\.id)))
                statusBanner = "Pruned \(items.count) safe worktrees (\(ByteFormatter.format(total)) freed)"
                onFreed?(FreedSummary(bytes: total, worktreeCount: items.count))
                return
            }
            let (outcomes, failures) = await cleaner.removeSafeWorktrees(items)
            let freed = outcomes.reduce(Int64(0)) { $0 + $1.freedBytes }
            let forcedCount = outcomes.count { $0.usedForceForRegenerableIgnored }

            if !outcomes.isEmpty {
                let noun = outcomes.count == 1 ? "worktree" : "worktrees"
                let forceNote = forcedCount > 0 ? "; --force used for regenerable caches" : ""
                statusBanner = "Pruned \(outcomes.count) \(noun) (\(ByteFormatter.format(freed)) freed\(forceNote))"
                onFreed?(FreedSummary(bytes: freed, worktreeCount: outcomes.count))
            }
            if let firstFailure = failures.first {
                if failures.count == 1 {
                    errorMessage = firstFailure.message
                } else {
                    errorMessage = "\(failures.count) worktrees could not be removed (first: \(firstFailure.message))"
                }
            }
            await refresh(forceSizeRefresh: false)

        case .pushBranch(let item):
            activeWorktreeID = item.id
            if isDemoMode {
                markDemoWorktreePushed(id: item.id)
                statusBanner = "Pushed \(item.branch ?? item.displayName) to origin"
                return
            }
            do {
                try await cleaner.pushWorktree(item)
                statusBanner = "Pushed \(item.branch ?? item.displayName) to origin"
                await refresh(forceSizeRefresh: false)
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    func revealInFinder(_ item: WorktreeItem) {
        guard !isDemoMode else { return }
        let url = URL(fileURLWithPath: item.path)
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func copyPath(_ item: WorktreeItem) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(item.path, forType: .string)
        statusBanner = "Copied path for \(item.displayName)"
    }

    private func startPeriodicScanning() {
        periodicTask?.cancel()
        periodicTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(Self.autoRescanIntervalSeconds))
                guard !Task.isCancelled, let self else { break }
                await self.refresh(forceSizeRefresh: false)
            }
        }
    }

    private func removeDemoWorktrees(ids: Set<String>) {
        var freed: Int64 = 0
        repos = repos.compactMap { group in
            let kept = group.worktrees.filter { item in
                if ids.contains(item.id) {
                    freed += item.sizeBytes
                    return false
                }
                return true
            }
            guard !kept.isEmpty else { return nil }
            return RepoGroup(
                id: group.id,
                repoPath: group.repoPath,
                repoName: group.repoName,
                defaultBranch: group.defaultBranch,
                worktrees: kept
            )
        }
        if let currentFree = freeDiskBytes {
            freeDiskBytes = currentFree + freed
        }
    }

    private func markDemoWorktreePushed(id: String) {
        repos = repos.map { group in
            let updated = group.worktrees.map { item -> WorktreeItem in
                guard item.id == id else { return item }
                return WorktreeItem(
                    id: item.id,
                    path: item.path,
                    displayName: item.displayName,
                    repoPath: item.repoPath,
                    repoName: item.repoName,
                    branch: item.branch,
                    headCommit: item.headCommit,
                    isDetached: item.isDetached,
                    isLocked: item.isLocked,
                    lockReason: item.lockReason,
                    isPrunable: item.isPrunable,
                    prunableReason: item.prunableReason,
                    dirtyCount: item.dirtyCount,
                    isMergedIntoDefault: item.isMergedIntoDefault,
                    isPushedToRemote: true,
                    unpushedCommitCount: 0,
                    regenerableIgnoredPaths: item.regenerableIgnoredPaths,
                    valuableIgnoredPaths: item.valuableIgnoredPaths,
                    sizeBytes: item.sizeBytes,
                    lastModified: item.lastModified,
                    safety: .safe
                )
            }
            return RepoGroup(
                id: group.id,
                repoPath: group.repoPath,
                repoName: group.repoName,
                defaultBranch: group.defaultBranch,
                worktrees: updated
            )
        }
    }
}
