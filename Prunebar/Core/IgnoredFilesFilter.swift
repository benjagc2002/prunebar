import Foundation

enum IgnoredFilesFilter {
    /// Directory names whose contents are regenerable build/dependency caches.
    static let regenerableDirectories: Set<String> = [
        "build",
        ".dart_tool",
        "Pods",
        "node_modules",
        "DerivedData",
        "target",
        ".next",
        "dist",
        "__pycache__",
    ]

    /// Exact file names that are OS/IDE metadata and safely regenerable.
    static let regenerableFileNames: Set<String> = [
        ".DS_Store",
    ]

    /// File name suffixes that are regenerable IDE state files.
    static let regenerableFileSuffixes: [String] = [
        ".xcuserstate",
    ]

    /// Returns true if the given relative path from `git status --porcelain --ignored`
    /// refers to a regenerable build/cache/OS artifact rather than a potentially valuable file.
    static func isRegenerable(_ rawPath: String) -> Bool {
        var normalized = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        if normalized.hasPrefix("./") {
            normalized.removeFirst(2)
        }
        while normalized.hasSuffix("/") {
            normalized.removeLast()
        }
        guard !normalized.isEmpty else { return false }

        let components = normalized.split(separator: "/").map(String.init)
        guard let lastComponent = components.last else { return false }

        if regenerableFileNames.contains(lastComponent) {
            return true
        }

        for suffix in regenerableFileSuffixes where lastComponent.hasSuffix(suffix) {
            return true
        }

        for component in components where regenerableDirectories.contains(component) {
            return true
        }

        return false
    }

    /// Splits a list of ignored paths into regenerable and valuable (non-regenerable) groups.
    static func partitionIgnoredPaths(_ paths: [String]) -> (regenerable: [String], valuable: [String]) {
        var regenerable: [String] = []
        var valuable: [String] = []

        for path in paths {
            if isRegenerable(path) {
                regenerable.append(path)
            } else {
                valuable.append(path)
            }
        }

        return (regenerable, valuable)
    }

    /// Parses output from `git -c core.quotePath=false status --porcelain --ignored`.
    static func parseStatusPorcelain(_ output: String) -> GitStatusSummary {
        let normalized = output.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = normalized.split(separator: "\n", omittingEmptySubsequences: true)

        var dirtyPaths: [String] = []
        var ignoredPaths: [String] = []

        for rawLine in lines {
            let line = String(rawLine)
            guard line.count >= 4 else { continue }

            let code = String(line.prefix(2))
            let pathPart = unquoteGitPath(String(line.dropFirst(3)))

            if code == "!!" {
                ignoredPaths.append(pathPart)
            } else {
                dirtyPaths.append(pathPart)
            }
        }

        let partitioned = partitionIgnoredPaths(ignoredPaths)
        return GitStatusSummary(
            dirtyCount: dirtyPaths.count,
            dirtyPaths: dirtyPaths,
            regenerableIgnoredPaths: partitioned.regenerable,
            valuableIgnoredPaths: partitioned.valuable
        )
    }

    /// Removes surrounding quotes and unescapes simple git-escaped sequences if git quoted a path.
    static func unquoteGitPath(_ raw: String) -> String {
        guard raw.count >= 2, raw.first == "\"", raw.last == "\"" else {
            return raw
        }
        let inner = raw.dropFirst().dropLast()
        var result = ""
        result.reserveCapacity(inner.count)

        var iterator = inner.makeIterator()
        while let ch = iterator.next() {
            if ch == "\\", let next = iterator.next() {
                switch next {
                case "\\": result.append("\\")
                case "\"": result.append("\"")
                case "t": result.append("\t")
                case "n": result.append("\n")
                case "r": result.append("\r")
                default:
                    result.append("\\")
                    result.append(next)
                }
            } else {
                result.append(ch)
            }
        }
        return result
    }
}
