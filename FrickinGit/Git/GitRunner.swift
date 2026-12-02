import Foundation

nonisolated struct GitResult: Sendable {
    let exitCode: Int32
    let stdout: Data
    let stderr: Data

    var output: String { String(decoding: stdout, as: UTF8.self) }
    var errorOutput: String { String(decoding: stderr, as: UTF8.self) }
    var trimmedOutput: String { output.trimmingCharacters(in: .whitespacesAndNewlines) }
}

nonisolated struct GitError: LocalizedError, Sendable {
    let arguments: [String]
    let result: GitResult

    var errorDescription: String? {
        let message = result.errorOutput.trimmingCharacters(in: .whitespacesAndNewlines)
        return message.isEmpty ? "git \(arguments.first ?? "") failed (exit \(result.exitCode))" : message
    }
}

/// Runs system git in one repository. Every git invocation in the app goes through here,
/// so environment hardening (no prompts, stable output) lives in one place.
nonisolated struct GitRunner: Sendable {
    let repoURL: URL
    var gitPath = "/usr/bin/git"

    /// Runs git and returns the result, whatever the exit code.
    func runAllowingFailure(_ arguments: [String]) async -> GitResult {
        let repoPath = repoURL.path
        let gitPath = gitPath
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(returning: Self.runBlocking(gitPath: gitPath, repoPath: repoPath, arguments: arguments))
            }
        }
    }

    /// Runs git and throws if it exits non-zero.
    @discardableResult
    func run(_ arguments: [String]) async throws -> GitResult {
        let result = await runAllowingFailure(arguments)
        guard result.exitCode == 0 else { throw GitError(arguments: arguments, result: result) }
        return result
    }

    private static func runBlocking(gitPath: String, repoPath: String, arguments: [String]) -> GitResult {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: gitPath)
        process.arguments = ["-c", "core.quotepath=off", "-c", "color.ui=false"] + arguments
        process.currentDirectoryURL = URL(fileURLWithPath: repoPath)

        var environment = ProcessInfo.processInfo.environment
        environment["GIT_TERMINAL_PROMPT"] = "0"   // never hang waiting on an invisible prompt
        environment["GIT_OPTIONAL_LOCKS"] = "0"    // read-only commands don't take index.lock
        environment["LC_ALL"] = "C"
        environment["GIT_PAGER"] = "cat"
        process.environment = environment

        let stdoutPipe = Pipe()
        let stderrPipe = Pipe()
        process.standardOutput = stdoutPipe
        process.standardError = stderrPipe
        process.standardInput = FileHandle.nullDevice

        do {
            try process.run()
        } catch {
            return GitResult(exitCode: -1, stdout: Data(), stderr: Data("Couldn't run git: \(error.localizedDescription)".utf8))
        }

        // Drain stderr on another thread so a full pipe can never deadlock us.
        let stderrBox = DataBox()
        let group = DispatchGroup()
        group.enter()
        DispatchQueue.global(qos: .utility).async {
            stderrBox.data = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            group.leave()
        }
        let out = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
        group.wait()
        process.waitUntilExit()
        return GitResult(exitCode: process.terminationStatus, stdout: out, stderr: stderrBox.data)
    }
}

private nonisolated final class DataBox: @unchecked Sendable {
    var data = Data()
}
