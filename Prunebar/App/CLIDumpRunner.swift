import Darwin
import Foundation

/// Runs a read-only worktree scan and prints structured JSON to stdout, then exits.
/// Usage: `Prunebar --dump [--root <path>]... [--depth <n>]`
enum CLIDumpRunner {
    static func runIfRequested(arguments: [String] = CommandLine.arguments) -> Never? {
        guard arguments.contains("--dump") else { return nil }

        var explicitRoots: [String] = []
        var explicitDepth: Int?

        var index = 1
        while index < arguments.count {
            let arg = arguments[index]
            if arg == "--root", index + 1 < arguments.count {
                explicitRoots.append(ScanSettings.expandTilde(arguments[index + 1]))
                index += 2
            } else if arg == "--depth", index + 1 < arguments.count, let parsed = Int(arguments[index + 1]) {
                explicitDepth = parsed
                index += 2
            } else {
                index += 1
            }
        }

        let stored = ScanSettings.load()
        let roots = explicitRoots.isEmpty ? stored.roots : explicitRoots
        let depth = explicitDepth ?? stored.depth

        let semaphore = DispatchSemaphore(value: 0)
        final class ResultBox: @unchecked Sendable {
            var exitCode: Int32 = 0
        }
        let box = ResultBox()

        Task {
            do {
                let scanner = WorktreeScanner()
                let scanResult = try await scanner.scan(roots: roots, maxDepth: depth, forceSizeRefresh: true)
                let payload = ScanDumpPayload(from: scanResult)

                let encoder = JSONEncoder()
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                encoder.dateEncodingStrategy = .iso8601
                let data = try encoder.encode(payload)
                if let output = String(data: data, encoding: .utf8) {
                    print(output)
                }
                box.exitCode = 0
            } catch {
                fputs("Prunebar --dump failed: \(error.localizedDescription)\n", stderr)
                box.exitCode = 1
            }
            semaphore.signal()
        }

        semaphore.wait()
        Darwin.exit(box.exitCode)
    }
}
