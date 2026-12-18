import Darwin
import Foundation

struct GitCommandResult: Equatable, Sendable {
    let exitCode: Int32
    let stdout: String
    let stderr: String

    var succeeded: Bool { exitCode == 0 }
}

enum GitRunnerError: Error, LocalizedError, Sendable {
    case gitNotFound
    case launchFailed(String)
    case commandFailed(arguments: [String], exitCode: Int32, stderr: String)

    var errorDescription: String? {
        switch self {
        case .gitNotFound:
            return "Git executable could not be found at /usr/bin/git or via PATH."
        case .launchFailed(let message):
            return "Failed to launch git: \(message)"
        case .commandFailed(let arguments, let exitCode, let stderr):
            let trimmed = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                return "git \(arguments.prefix(3).joined(separator: " ")) failed with exit code \(exitCode)."
            }
            return trimmed
        }
    }
}

final class GitRunner: Sendable {
    let gitExecutableURL: URL?

    init(gitExecutableURL: URL? = nil) {
        if let gitExecutableURL {
            self.gitExecutableURL = gitExecutableURL
        } else {
            self.gitExecutableURL = Self.resolveGitExecutable()
        }
    }

    /// Resolves `/usr/bin/git` directly first, falling back to `zsh -lc 'command -v git'`
    /// with fixed arguments (never interpolating paths into a shell string).
    static func resolveGitExecutable(fileManager: FileManager = .default) -> URL? {
        let standardPath = "/usr/bin/git"
        if fileManager.isExecutableFile(atPath: standardPath) {
            return URL(fileURLWithPath: standardPath)
        }

        let zshPath = "/bin/zsh"
        guard fileManager.isExecutableFile(atPath: zshPath) else {
            return nil
        }

        if let result = try? runSynchronously(
            executableURL: URL(fileURLWithPath: zshPath),
            arguments: ["-lc", "command -v git"],
            currentDirectory: nil,
            environmentOverrides: [:]
        ), result.succeeded {
            let resolved = result.stdout.trimmingCharacters(in: .whitespacesAndNewlines)
            if !resolved.isEmpty, fileManager.isExecutableFile(atPath: resolved) {
                return URL(fileURLWithPath: resolved)
            }
        }

        return nil
    }

    func run(
        _ arguments: [String],
        currentDirectory: String? = nil,
        environmentOverrides: [String: String] = [:]
    ) async throws -> GitCommandResult {
        guard let executableURL = gitExecutableURL else {
            throw GitRunnerError.gitNotFound
        }

        var env = environmentOverrides
        if env["GIT_TERMINAL_PROMPT"] == nil {
            env["GIT_TERMINAL_PROMPT"] = "0"
        }

        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    let result = try Self.runSynchronously(
                        executableURL: executableURL,
                        arguments: arguments,
                        currentDirectory: currentDirectory,
                        environmentOverrides: env
                    )
                    continuation.resume(returning: result)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    func runChecked(
        _ arguments: [String],
        currentDirectory: String? = nil,
        environmentOverrides: [String: String] = [:]
    ) async throws -> String {
        let result = try await run(
            arguments,
            currentDirectory: currentDirectory,
            environmentOverrides: environmentOverrides
        )
        guard result.succeeded else {
            throw GitRunnerError.commandFailed(
                arguments: arguments,
                exitCode: result.exitCode,
                stderr: result.stderr
            )
        }
        return result.stdout
    }

    /// Executes a process with explicit executable URL and argument array (never shell interpolation),
    /// draining stdout and stderr simultaneously via `poll()` to prevent pipe deadlocks.
    private static func runSynchronously(
        executableURL: URL,
        arguments: [String],
        currentDirectory: String?,
        environmentOverrides: [String: String]
    ) throws -> GitCommandResult {
        let process = Process()
        process.executableURL = executableURL
        process.arguments = arguments

        if let currentDirectory {
            process.currentDirectoryURL = URL(fileURLWithPath: currentDirectory, isDirectory: true)
        }

        var environment = ProcessInfo.processInfo.environment
        for (key, value) in environmentOverrides {
            environment[key] = value
        }
        process.environment = environment

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        process.standardInput = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            throw GitRunnerError.launchFailed(error.localizedDescription)
        }

        // Close parent's write handles so reading reaches EOF once the child exits.
        try? stdoutPipe.fileHandleForWriting.close()
        try? stderrPipe.fileHandleForWriting.close()

        let (stdoutData, stderrData) = drainPipes(
            stdoutFD: stdoutPipe.fileHandleForReading.fileDescriptor,
            stderrFD: stderrPipe.fileHandleForReading.fileDescriptor
        )

        try? stdoutPipe.fileHandleForReading.close()
        try? stderrPipe.fileHandleForReading.close()

        process.waitUntilExit()

        let stdout = String(decoding: stdoutData, as: UTF8.self)
        let stderr = String(decoding: stderrData, as: UTF8.self)

        return GitCommandResult(
            exitCode: process.terminationStatus,
            stdout: stdout,
            stderr: stderr
        )
    }

    private static func drainPipes(stdoutFD: Int32, stderrFD: Int32) -> (Data, Data) {
        var stdoutData = Data()
        var stderrData = Data()

        var stdoutOpen = true
        var stderrOpen = true
        var buffer = [UInt8](repeating: 0, count: 16_384)

        while stdoutOpen || stderrOpen {
            var pollFDs: [pollfd] = []
            if stdoutOpen {
                pollFDs.append(pollfd(fd: stdoutFD, events: Int16(POLLIN), revents: 0))
            }
            if stderrOpen {
                pollFDs.append(pollfd(fd: stderrFD, events: Int16(POLLIN), revents: 0))
            }

            let ready = pollFDs.withUnsafeMutableBufferPointer { ptr -> Int32 in
                Darwin.poll(ptr.baseAddress, nfds_t(ptr.count), -1)
            }

            if ready < 0 {
                if errno == EINTR {
                    continue
                }
                break
            }

            for entry in pollFDs {
                let events = Int32(entry.revents)
                if (events & (POLLIN | POLLHUP | POLLERR | POLLNVAL)) == 0 {
                    continue
                }

                let bytesRead = buffer.withUnsafeMutableBytes { rawBuf -> ssize_t in
                    guard let base = rawBuf.baseAddress else { return 0 }
                    return Darwin.read(entry.fd, base, rawBuf.count)
                }

                if bytesRead > 0 {
                    if entry.fd == stdoutFD {
                        stdoutData.append(contentsOf: buffer[0 ..< Int(bytesRead)])
                    } else {
                        stderrData.append(contentsOf: buffer[0 ..< Int(bytesRead)])
                    }
                } else if bytesRead == 0 || (bytesRead < 0 && errno != EINTR) {
                    if entry.fd == stdoutFD {
                        stdoutOpen = false
                    } else {
                        stderrOpen = false
                    }
                }
            }
        }

        return (stdoutData, stderrData)
    }
}
