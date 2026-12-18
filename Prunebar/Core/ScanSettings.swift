import Foundation

struct ScanSettings: Equatable, Codable, Sendable {
    static let defaultDepth = 3
    static let minDepth = 1
    static let maxDepth = 6

    private static let rootsKey = "prunebar.scanRoots"
    private static let depthKey = "prunebar.scanDepth"

    var roots: [String]
    var depth: Int

    init(roots: [String], depth: Int = ScanSettings.defaultDepth) {
        self.roots = Self.deduplicateNormalized(roots)
        self.depth = min(max(depth, Self.minDepth), Self.maxDepth)
    }

    static func defaultRoots(
        fileManager: FileManager = .default,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> [String] {
        let candidates = ["Developer", "Projects", "code"]
        var existing: [String] = []
        for folder in candidates {
            let url = homeDirectory.appendingPathComponent(folder, isDirectory: true)
            var isDir: ObjCBool = false
            if fileManager.fileExists(atPath: url.path, isDirectory: &isDir), isDir.boolValue {
                existing.append(url.standardizedFileURL.path)
            }
        }
        return existing
    }

    static func load(from defaults: UserDefaults = .standard) -> ScanSettings {
        let savedRoots = defaults.stringArray(forKey: rootsKey)
        let roots = savedRoots ?? defaultRoots()
        let savedDepth = defaults.object(forKey: depthKey) as? Int ?? defaultDepth
        return ScanSettings(roots: roots, depth: savedDepth)
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(roots, forKey: Self.rootsKey)
        defaults.set(depth, forKey: Self.depthKey)
    }

    static func expandTilde(_ path: String, homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) -> String {
        if path == "~" {
            return homeDirectory.path
        }
        if path.hasPrefix("~/") {
            let remainder = String(path.dropFirst(2))
            return homeDirectory.appendingPathComponent(remainder).standardizedFileURL.path
        }
        return URL(fileURLWithPath: path).standardizedFileURL.path
    }

    static func abbreviateHome(_ path: String, homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser) -> String {
        let home = homeDirectory.standardizedFileURL.path
        if path == home {
            return "~"
        }
        if path.hasPrefix(home + "/") {
            return "~" + path.dropFirst(home.count)
        }
        return path
    }

    private static func deduplicateNormalized(_ paths: [String]) -> [String] {
        var seen: Set<String> = []
        var result: [String] = []
        for raw in paths {
            let expanded = expandTilde(raw.trimmingCharacters(in: .whitespacesAndNewlines))
            guard !expanded.isEmpty else { continue }
            if seen.insert(expanded).inserted {
                result.append(expanded)
            }
        }
        return result
    }
}
