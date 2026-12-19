import XCTest

final class DiskBreakdownTests: XCTestCase {
    private func item(_ name: String, _ safety: SafetyClass, _ bytes: Int64) -> WorktreeItem {
        WorktreeItem(
            id: name, path: "~/code/lumen/\(name)", displayName: name,
            repoPath: "~/code/lumen", repoName: "lumen", branch: name, headCommit: nil,
            isDetached: false, isLocked: safety == .dirtyLocked, lockReason: nil,
            isPrunable: false, prunableReason: nil, dirtyCount: 0,
            isMergedIntoDefault: safety == .safe, isPushedToRemote: safety == .safe,
            unpushedCommitCount: 0, regenerableIgnoredPaths: [], valuableIgnoredPaths: [],
            sizeBytes: bytes, lastModified: nil, safety: safety
        )
    }

    private var sample: [WorktreeItem] {
        [
            item("a", .safe, 1_600_000_000),
            item("b", .safe, 1_400_000_000),
            item("c", .review, 500_000_000),
            item("d", .unpushed, 300_000_000),
            item("e", .dirtyLocked, 200_000_000),
        ]
    }

    func testFractionsSumToOne() {
        let breakdown = DiskBreakdown(items: sample)
        XCTAssertEqual(breakdown.fractions.reduce(0, +), 1, accuracy: 1e-9)
        XCTAssertEqual(breakdown.fraction(for: .safe), 0.75, accuracy: 1e-9)
        XCTAssertEqual(breakdown.fraction(for: .review), 0.125, accuracy: 1e-9)
        XCTAssertEqual(breakdown.fraction(for: .unpushed), 0.075, accuracy: 1e-9)
        XCTAssertEqual(breakdown.fraction(for: .dirtyLocked), 0.05, accuracy: 1e-9)
    }

    func testSegmentsAreContiguousAndCoverTheRing() {
        let segments = DiskBreakdown(items: sample).segments
        XCTAssertEqual(segments.map(\.safety), [.safe, .review, .unpushed, .dirtyLocked])
        XCTAssertEqual(segments.first?.start ?? -1, 0, accuracy: 1e-9)
        XCTAssertEqual(segments.last?.end ?? -1, 1, accuracy: 1e-9)
        for (previous, next) in zip(segments, segments.dropFirst()) {
            XCTAssertEqual(previous.end, next.start, accuracy: 1e-9)
        }
    }

    func testSingleClassFillsWholeRingAndSkipsEmptyClasses() {
        let breakdown = DiskBreakdown(items: [item("a", .unpushed, 10), item("b", .unpushed, 30)])
        XCTAssertEqual(breakdown.segments.count, 1)
        XCTAssertEqual(breakdown.segments[0].safety, .unpushed)
        XCTAssertEqual(breakdown.segments[0].fraction, 1, accuracy: 1e-9)
        XCTAssertEqual(breakdown.safeFraction, 0)
    }

    func testEmptyState() {
        let breakdown = DiskBreakdown(items: [])
        XCTAssertTrue(breakdown.isEmpty)
        XCTAssertEqual(breakdown.fractions, [0, 0, 0, 0])
        XCTAssertTrue(breakdown.segments.isEmpty)
        XCTAssertEqual(breakdown.safeFraction, 0)
        XCTAssertEqual(breakdown.headline, "No worktrees found")
        XCTAssertNil(breakdown.pruneButtonTitle)
        XCTAssertEqual(breakdown.worktreeCountLabel, "0 worktrees")
    }

    func testZeroByteWorktreesDoNotDivideByZero() {
        let breakdown = DiskBreakdown(items: [item("a", .safe, 0)])
        XCTAssertFalse(breakdown.isEmpty)
        XCTAssertEqual(breakdown.fractions, [0, 0, 0, 0])
        XCTAssertTrue(breakdown.segments.isEmpty)
    }

    func testHeadlineAndPruneTitle() {
        let breakdown = DiskBreakdown(items: sample)
        XCTAssertEqual(breakdown.headline, "3.0 GB safe to free")
        XCTAssertEqual(breakdown.headlineValue, "3.0 GB")
        XCTAssertEqual(breakdown.pruneButtonTitle, "Prune 2 safe")
        XCTAssertEqual(breakdown.worktreeCountLabel, "5 worktrees")
        XCTAssertEqual(breakdown.centerParts.value, "4.0")
        XCTAssertEqual(breakdown.centerParts.unit, "GB")
    }

    func testHeadlineWhenNothingIsSafe() {
        let breakdown = DiskBreakdown(items: [item("a", .review, 1_000_000), item("b", .dirtyLocked, 2_000_000)])
        XCTAssertEqual(breakdown.headline, "Nothing safe to free")
        XCTAssertNil(breakdown.headlineValue)
        XCTAssertNil(breakdown.pruneButtonTitle)
    }

    func testSingularLabels() {
        let breakdown = DiskBreakdown(items: [item("a", .safe, 587_000_000)])
        XCTAssertEqual(breakdown.worktreeCountLabel, "1 worktree")
        XCTAssertEqual(breakdown.headline, "587 MB safe to free")
        XCTAssertEqual(breakdown.pruneButtonTitle, "Prune 1 safe")
    }

    func testGroupingPutsSafeFirstAndSortsBySizeDescending() {
        let groups = DiskBreakdown.grouped(sample.reversed())
        XCTAssertEqual(groups.map(\.safety), [.safe, .review, .unpushed, .dirtyLocked])
        XCTAssertEqual(groups[0].items.map(\.displayName), ["a", "b"])
    }

    func testGroupingOmitsEmptyClasses() {
        let groups = DiskBreakdown.grouped([item("x", .unpushed, 1), item("y", .safe, 2)])
        XCTAssertEqual(groups.map(\.safety), [.safe, .unpushed])
    }

    func testFreedSummaryText() {
        let freed = FreedSummary(bytes: 3_000_000_000, worktreeCount: 3)
        XCTAssertEqual(freed.text, "Freed 3.0 GB")
        XCTAssertEqual(freed.detail, "3 worktrees pruned")
        XCTAssertEqual(FreedSummary(bytes: 587_000_000, worktreeCount: 1).detail, "1 worktree pruned")
    }

    func testByteFormatterParts() {
        XCTAssertEqual(ByteFormatter.parts(1_600_000_000).value, "1.6")
        XCTAssertEqual(ByteFormatter.parts(1_600_000_000).unit, "GB")
        XCTAssertEqual(ByteFormatter.parts(587_000_000).value, "587")
        XCTAssertEqual(ByteFormatter.parts(587_000_000).unit, "MB")
        XCTAssertEqual(ByteFormatter.parts(0).value, "0")
    }
}
