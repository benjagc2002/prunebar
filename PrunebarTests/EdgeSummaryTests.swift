import XCTest

final class EdgeSummaryTests: XCTestCase {
    private func item(_ id: String, _ safety: SafetyClass, bytes: Int64) -> WorktreeItem {
        WorktreeItem(
            id: id, path: "~/code/lumen/\(id)", displayName: id,
            repoPath: "~/code/lumen", repoName: "lumen", branch: id, headCommit: nil,
            isDetached: false, isLocked: safety == .dirtyLocked, lockReason: nil,
            isPrunable: false, prunableReason: nil, dirtyCount: 0,
            isMergedIntoDefault: safety == .safe, isPushedToRemote: safety == .safe,
            unpushedCommitCount: 0, regenerableIgnoredPaths: [], valuableIgnoredPaths: [],
            sizeBytes: bytes, lastModified: nil, safety: safety
        )
    }

    private func summary(free: Int64?, volume: Int64?, items: [WorktreeItem]) -> EdgeSummary {
        EdgeSummary(breakdown: DiskBreakdown(items: items), freeBytes: free, volumeBytes: volume)
    }

    private let gb: Int64 = 1_000_000_000

    func testAttentionOnlyWhenFreeSpaceUnderTenPercent() {
        let items = [item("a", .safe, bytes: 3 * gb)]
        XCTAssertTrue(summary(free: 9 * gb, volume: 100 * gb, items: items).needsAttention)
        XCTAssertFalse(summary(free: 10 * gb, volume: 100 * gb, items: items).needsAttention)
        XCTAssertFalse(summary(free: 40 * gb, volume: 100 * gb, items: items).needsAttention)
    }

    func testSafeWorktreesAloneAreNotAttention() {
        let items = [item("a", .safe, bytes: 50 * gb), item("b", .safe, bytes: 20 * gb)]
        XCTAssertFalse(summary(free: 300 * gb, volume: 500 * gb, items: items).needsAttention)
    }

    func testUnknownDiskNumbersAreNotAttention() {
        XCTAssertFalse(summary(free: nil, volume: 100 * gb, items: []).needsAttention)
        XCTAssertFalse(summary(free: 1 * gb, volume: nil, items: []).needsAttention)
        XCTAssertFalse(summary(free: 1 * gb, volume: 0, items: []).needsAttention)
    }

    func testAccessibilityValueNamesTheSafeSize() {
        let s = summary(free: 300 * gb, volume: 500 * gb,
                        items: [item("a", .safe, bytes: 2_000_000_000), item("b", .safe, bytes: 1_300_000_000)])
        let value = s.accessibilityValue(safeFormat: "%@ safe to free", cleanText: "All clean", lowDiskText: "disk almost full")
        XCTAssertEqual(value, "\(ByteFormatter.format(s.safeBytes)) safe to free")
        XCTAssertTrue(value.hasSuffix("safe to free"))
    }

    func testAccessibilityValueWhenCleanAndWhenDiskIsLow() {
        let clean = summary(free: 300 * gb, volume: 500 * gb, items: [item("a", .review, bytes: gb)])
        XCTAssertTrue(clean.isClean)
        XCTAssertEqual(clean.accessibilityValue(safeFormat: "%@ safe to free", cleanText: "All clean", lowDiskText: "disk almost full"),
                       "All clean")

        let low = summary(free: 5 * gb, volume: 100 * gb, items: [item("a", .safe, bytes: gb)])
        let value = low.accessibilityValue(safeFormat: "%@ safe to free", cleanText: "All clean", lowDiskText: "disk almost full")
        XCTAssertTrue(value.hasSuffix(", disk almost full"))
    }

    func testPruneButtonHitTestsBottomRightOfContent() {
        let content = CGRect(x: 0, y: 100, width: 226, height: 250)
        let button = EdgePruneButton.rect(in: content)
        XCTAssertEqual(button.maxX, content.maxX)
        XCTAssertEqual(button.minY, content.minY)
        XCTAssertTrue(EdgePruneButton.hit(CGPoint(x: button.midX, y: button.midY), contentRect: content))
        XCTAssertFalse(EdgePruneButton.hit(CGPoint(x: content.minX + 10, y: content.maxY - 10), contentRect: content))
        XCTAssertFalse(EdgePruneButton.hit(CGPoint(x: button.midX, y: button.maxY + 30), contentRect: content))
    }
}
