import XCTest

final class WorktreeIntegrationTests: XCTestCase {
    func testScanClassifyAndSafeVsDirtyRemovalInTempRepo() async throws {
        let fm = FileManager.default
        let tempRoot = fm.temporaryDirectory.appendingPathComponent("prunebar-integration-\(UUID().uuidString)", isDirectory: true)
        try fm.createDirectory(at: tempRoot, withIntermediateDirectories: true)
        defer {
            try? fm.removeItem(at: tempRoot)
        }

        let repoURL = tempRoot.appendingPathComponent("sample-repo", isDirectory: true)
        try fm.createDirectory(at: repoURL, withIntermediateDirectories: true)

        let git = GitRunner()

        // 1. Initialize repo with a main branch and initial commit
        _ = try await git.runChecked(["init", "-b", "main"], currentDirectory: repoURL.path)
        _ = try await git.runChecked(["config", "user.name", "Prunebar Test"], currentDirectory: repoURL.path)
        _ = try await git.runChecked(["config", "user.email", "test@example.com"], currentDirectory: repoURL.path)

        let readmeURL = repoURL.appendingPathComponent("README.md")
        try "# Sample Repo\n".write(to: readmeURL, atomically: true, encoding: .utf8)
        _ = try await git.runChecked(["add", "README.md"], currentDirectory: repoURL.path)
        _ = try await git.runChecked(["commit", "-m", "Initial commit"], currentDirectory: repoURL.path)

        // 2. Create two worktrees:
        //    - wt-safe: clean and merged into main
        //    - wt-dirty: has an uncommitted untracked file
        let safeWorktreeURL = tempRoot.appendingPathComponent("wt-safe", isDirectory: true)
        let dirtyWorktreeURL = tempRoot.appendingPathComponent("wt-dirty", isDirectory: true)

        _ = try await git.runChecked(
            ["worktree", "add", "-b", "feat/safe", safeWorktreeURL.path, "main"],
            currentDirectory: repoURL.path
        )
        _ = try await git.runChecked(
            ["worktree", "add", "-b", "feat/dirty", dirtyWorktreeURL.path, "main"],
            currentDirectory: repoURL.path
        )

        // Make a commit on feat/safe and merge it back into main so it is genuinely merged + clean
        let featureFileURL = safeWorktreeURL.appendingPathComponent("feature.txt")
        try "shipped feature\n".write(to: featureFileURL, atomically: true, encoding: .utf8)
        _ = try await git.runChecked(["add", "feature.txt"], currentDirectory: safeWorktreeURL.path)
        _ = try await git.runChecked(["commit", "-m", "Add feature"], currentDirectory: safeWorktreeURL.path)
        _ = try await git.runChecked(["merge", "--ff-only", "feat/safe"], currentDirectory: repoURL.path)

        // Add an uncommitted file to wt-dirty
        let dirtyFileURL = dirtyWorktreeURL.appendingPathComponent("wip.txt")
        try "uncommitted work\n".write(to: dirtyFileURL, atomically: true, encoding: .utf8)

        // 3. Scan with WorktreeScanner
        let scanner = WorktreeScanner(git: git)
        let scanResult = try await scanner.scan(roots: [tempRoot.path], maxDepth: 2)

        XCTAssertEqual(scanResult.repos.count, 1)
        let repoGroup = try XCTUnwrap(scanResult.repos.first)
        XCTAssertEqual(repoGroup.repoName, "sample-repo")
        XCTAssertEqual(repoGroup.worktrees.count, 2)

        let safeItem = try XCTUnwrap(repoGroup.worktrees.first { $0.displayName == "wt-safe" })
        let dirtyItem = try XCTUnwrap(repoGroup.worktrees.first { $0.displayName == "wt-dirty" })

        XCTAssertEqual(safeItem.safety, .safe)
        XCTAssertTrue(safeItem.isMergedIntoDefault)
        XCTAssertEqual(safeItem.dirtyCount, 0)

        XCTAssertEqual(dirtyItem.safety, .dirtyLocked)
        XCTAssertEqual(dirtyItem.dirtyCount, 1)

        // 4. Removal must be REFUSED for the dirty worktree
        let cleaner = WorktreeCleaner(git: git, scanner: scanner)
        do {
            _ = try await cleaner.removeWorktree(dirtyItem)
            XCTFail("Expected removal of dirty worktree to be refused")
        } catch let error as WorktreeCleanError {
            if case .refusedNotSafe(_, let safety, _) = error {
                XCTAssertEqual(safety, .dirtyLocked)
            } else {
                XCTFail("Unexpected WorktreeCleanError: \(error)")
            }
        }
        XCTAssertTrue(fm.fileExists(atPath: dirtyWorktreeURL.path), "Dirty worktree directory must remain untouched")

        // 5. Removal must SUCCEED for the safe worktree, keeping its branch intact
        let outcome = try await cleaner.removeWorktree(safeItem)
        XCTAssertEqual(outcome.path, safeItem.path)
        XCTAssertFalse(outcome.usedForceForRegenerableIgnored)
        XCTAssertFalse(fm.fileExists(atPath: safeWorktreeURL.path), "Safe worktree directory should be removed")

        // Verify branch feat/safe was NOT deleted
        let branchCheck = try await git.run(["rev-parse", "--verify", "--quiet", "refs/heads/feat/safe"], currentDirectory: repoURL.path)
        XCTAssertTrue(branchCheck.succeeded, "Branches must never be deleted when removing worktrees")

        // Rescan confirms only wt-dirty remains
        let postScan = try await scanner.scan(roots: [tempRoot.path], maxDepth: 2)
        XCTAssertEqual(postScan.allWorktrees.map(\.displayName), ["wt-dirty"])
    }
}
