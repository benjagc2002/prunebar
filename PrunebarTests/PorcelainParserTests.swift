import XCTest

final class PorcelainParserTests: XCTestCase {
    func testParsesMainAndLinkedWorktreesIncludingLockedDetachedPrunable() {
        let output = """
        worktree /tmp/repos/my-app
        HEAD 1111111111111111111111111111111111111111
        branch refs/heads/main

        worktree /tmp/repos/my-app/.claude/worktrees/wt-onboarding-v2
        HEAD 2222222222222222222222222222222222222222
        branch refs/heads/feat/onboarding-v2

        worktree /tmp/repos/my-app-redesign
        HEAD 3333333333333333333333333333333333333333
        branch refs/heads/wt-redesign
        locked active agent session

        worktree /tmp/repos/my-app-locked-no-reason
        HEAD 4444444444444444444444444444444444444444
        branch refs/heads/locked-branch
        locked

        worktree /tmp/repos/my-app detached
        HEAD 5555555555555555555555555555555555555555
        detached

        worktree /tmp/repos/my-app-gone
        HEAD 6666666666666666666666666666666666666666
        branch refs/heads/stale-branch
        prunable gitdir file points to non-existent location

        """

        let all = PorcelainParser.parseWorktrees(output)
        XCTAssertEqual(all.count, 6)
        XCTAssertEqual(all[0].path, "/tmp/repos/my-app")
        XCTAssertEqual(all[0].branchName, "main")

        let linked = PorcelainParser.linkedWorktrees(from: output)
        XCTAssertEqual(linked.count, 5)

        // 1. Standard linked worktree
        XCTAssertEqual(linked[0].path, "/tmp/repos/my-app/.claude/worktrees/wt-onboarding-v2")
        XCTAssertEqual(linked[0].branchName, "feat/onboarding-v2")
        XCTAssertFalse(linked[0].isDetached)
        XCTAssertFalse(linked[0].isLocked)
        XCTAssertFalse(linked[0].isPrunable)

        // 2. Locked with reason
        XCTAssertTrue(linked[1].isLocked)
        XCTAssertEqual(linked[1].lockReason, "active agent session")

        // 3. Locked without reason
        XCTAssertTrue(linked[2].isLocked)
        XCTAssertNil(linked[2].lockReason)

        // 4. Detached HEAD with space in path
        XCTAssertEqual(linked[3].path, "/tmp/repos/my-app detached")
        XCTAssertTrue(linked[3].isDetached)
        XCTAssertNil(linked[3].branchName)

        // 5. Prunable with reason
        XCTAssertTrue(linked[4].isPrunable)
        XCTAssertEqual(linked[4].prunableReason, "gitdir file points to non-existent location")
    }

    func testSkipsBareEntryAndHandlesEmptyInput() {
        XCTAssertEqual(PorcelainParser.parseWorktrees(""), [])
        XCTAssertEqual(PorcelainParser.linkedWorktrees(from: "   \n\n"), [])

        let bareOutput = """
        worktree /tmp/repos/bare.git
        bare

        worktree /tmp/repos/wt-1
        HEAD aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa
        branch refs/heads/feat/one
        prunable
        """

        let linked = PorcelainParser.linkedWorktrees(from: bareOutput)
        XCTAssertEqual(linked.count, 1)
        XCTAssertEqual(linked[0].path, "/tmp/repos/wt-1")
        XCTAssertTrue(linked[0].isPrunable)
        XCTAssertNil(linked[0].prunableReason)
    }
}
