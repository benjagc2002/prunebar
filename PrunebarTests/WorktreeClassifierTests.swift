import XCTest

final class WorktreeClassifierTests: XCTestCase {
    private struct ClassificationCase {
        let name: String
        let signals: ClassificationSignals
        let expected: SafetyClass
    }

    func testTableDrivenClassificationRules() {
        let cases: [ClassificationCase] = [
            ClassificationCase(
                name: "Clean and merged into default branch -> safe",
                signals: ClassificationSignals(isMergedIntoDefault: true),
                expected: .safe
            ),
            ClassificationCase(
                name: "Clean and pushed to upstream/origin (not merged) -> safe",
                signals: ClassificationSignals(isPushedToRemote: true),
                expected: .safe
            ),
            ClassificationCase(
                name: "Clean, merged, with only regenerable ignored files -> safe",
                signals: ClassificationSignals(
                    isMergedIntoDefault: true,
                    regenerableIgnoredPaths: ["node_modules/", "build/", ".DS_Store"]
                ),
                expected: .safe
            ),
            ClassificationCase(
                name: "Clean, merged, with valuable ignored file -> review",
                signals: ClassificationSignals(
                    isMergedIntoDefault: true,
                    regenerableIgnoredPaths: ["node_modules/"],
                    valuableIgnoredPaths: [".env"]
                ),
                expected: .review
            ),
            ClassificationCase(
                name: "Clean, pushed, with valuable ignored file -> review",
                signals: ClassificationSignals(
                    isPushedToRemote: true,
                    valuableIgnoredPaths: ["secrets.json"]
                ),
                expected: .review
            ),
            ClassificationCase(
                name: "Clean, neither merged nor pushed -> unpushed",
                signals: ClassificationSignals(unpushedCommitCount: 3),
                expected: .unpushed
            ),
            ClassificationCase(
                name: "Dirty even if merged and pushed -> dirtyLocked",
                signals: ClassificationSignals(
                    dirtyCount: 2,
                    isMergedIntoDefault: true,
                    isPushedToRemote: true
                ),
                expected: .dirtyLocked
            ),
            ClassificationCase(
                name: "Locked even if clean and merged -> dirtyLocked",
                signals: ClassificationSignals(
                    isLocked: true,
                    lockReason: "active session",
                    isMergedIntoDefault: true
                ),
                expected: .dirtyLocked
            ),
            ClassificationCase(
                name: "Dirty and locked -> dirtyLocked",
                signals: ClassificationSignals(
                    dirtyCount: 6,
                    isLocked: true
                ),
                expected: .dirtyLocked
            ),
            ClassificationCase(
                name: "Detached HEAD not reachable from remote -> unpushed",
                signals: ClassificationSignals(
                    isDetached: true,
                    isMergedIntoDefault: true,
                    isReachableFromRemote: false
                ),
                expected: .unpushed
            ),
            ClassificationCase(
                name: "Detached HEAD reachable from remote -> safe",
                signals: ClassificationSignals(
                    isDetached: true,
                    isReachableFromRemote: true
                ),
                expected: .safe
            ),
            ClassificationCase(
                name: "Detached HEAD reachable from remote with valuable ignored -> review",
                signals: ClassificationSignals(
                    isDetached: true,
                    isReachableFromRemote: true,
                    valuableIgnoredPaths: [".env.local"]
                ),
                expected: .review
            ),
            ClassificationCase(
                name: "Detached HEAD dirty -> dirtyLocked",
                signals: ClassificationSignals(
                    dirtyCount: 1,
                    isDetached: true,
                    isReachableFromRemote: true
                ),
                expected: .dirtyLocked
            ),
            ClassificationCase(
                name: "Prunable merged unlocked -> safe",
                signals: ClassificationSignals(
                    isPrunable: true,
                    isMergedIntoDefault: true
                ),
                expected: .safe
            ),
            ClassificationCase(
                name: "Prunable merged but locked -> dirtyLocked",
                signals: ClassificationSignals(
                    isLocked: true,
                    isPrunable: true,
                    isMergedIntoDefault: true
                ),
                expected: .dirtyLocked
            ),
        ]

        for testCase in cases {
            let actual = WorktreeClassifier.classify(testCase.signals)
            XCTAssertEqual(actual, testCase.expected, "Failed case: \(testCase.name)")
        }
    }

    func testReasonLineFormatting() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let fiftyFourDaysAgo = now.addingTimeInterval(-54 * 86_400)

        let safeItem = WorktreeItem(
            id: "/tmp/wt-1",
            path: "/tmp/wt-1",
            displayName: "wt-onboarding-v2",
            repoPath: "/tmp/my-app",
            repoName: "my-app",
            branch: "wt-onboarding-v2",
            headCommit: "abc",
            isDetached: false,
            isLocked: false,
            lockReason: nil,
            isPrunable: false,
            prunableReason: nil,
            dirtyCount: 0,
            isMergedIntoDefault: true,
            isPushedToRemote: true,
            unpushedCommitCount: 0,
            regenerableIgnoredPaths: [],
            valuableIgnoredPaths: [],
            sizeBytes: 587_000_000,
            lastModified: fiftyFourDaysAgo,
            safety: .safe
        )

        XCTAssertEqual(safeItem.reasonLine(now: now), "merged · pushed · idle 54 d")
    }
}
