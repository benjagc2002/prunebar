import XCTest

final class IgnoredFilesFilterTests: XCTestCase {
    func testRegenerablePathsAreExcluded() {
        let regenerableSamples = [
            "build/",
            "apps/ios/build/Debug-iphonesimulator/App.app",
            ".dart_tool/",
            "packages/mobile/.dart_tool/package_config.json",
            "Pods/",
            "ios/Pods/Manifest.lock",
            "node_modules/",
            "apps/web/node_modules/",
            "DerivedData/",
            "target/",
            "crates/core/target/debug/bin",
            ".next/",
            "web/.next/cache/",
            "dist/",
            "__pycache__/",
            "scripts/__pycache__/foo.pyc",
            ".DS_Store",
            "src/views/.DS_Store",
            "App.xcodeproj/project.xcworkspace/xcuserdata/dev.xcuserdatad/UserInterfaceState.xcuserstate",
            "./node_modules/",
        ]

        for sample in regenerableSamples {
            XCTAssertTrue(
                IgnoredFilesFilter.isRegenerable(sample),
                "Expected '\(sample)' to be classified as regenerable"
            )
        }
    }

    func testValuableIgnoredPathsArePreserved() {
        let valuableSamples = [
            ".env",
            ".env.local",
            "apps/api/.env.production",
            "secrets/service-account.json",
            "local.sqlite",
            "my_build_notes.md",
            "config/overrides.plist",
            "docs/target_metrics.csv",
            "notes/dist_plan.txt",
        ]

        for sample in valuableSamples {
            XCTAssertFalse(
                IgnoredFilesFilter.isRegenerable(sample),
                "Expected '\(sample)' to be classified as valuable (non-regenerable)"
            )
        }
    }

    func testParseStatusPorcelainSeparatesDirtyRegenerableAndValuableIgnored() {
        let statusOutput = """
         M Sources/App.swift
        ?? scratch.txt
        !! node_modules/
        !! apps/web/.next/
        !! .DS_Store
        !! .env.local
        !! "config/secret keys.json"
        !! App.xcodeproj/xcuserdata/user.xcuserdatad/UserInterfaceState.xcuserstate
        """

        let summary = IgnoredFilesFilter.parseStatusPorcelain(statusOutput)
        XCTAssertEqual(summary.dirtyCount, 2)
        XCTAssertEqual(summary.dirtyPaths, ["Sources/App.swift", "scratch.txt"])
        XCTAssertEqual(summary.regenerableIgnoredPaths.count, 4)
        XCTAssertEqual(summary.valuableIgnoredPaths, [".env.local", "config/secret keys.json"])
        XCTAssertTrue(summary.hasRegenerableIgnoredFiles)
        XCTAssertTrue(summary.hasValuableIgnoredFiles)
    }
}
