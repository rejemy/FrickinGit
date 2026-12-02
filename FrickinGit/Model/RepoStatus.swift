import Foundation

/// Whether a changed file's latest version is in the branch commit or only on disk.
nonisolated enum FileState: Sendable {
    case uncommitted
    case committed
}

nonisolated enum ChangeKind: Sendable {
    case added, modified, deleted, renamed, conflicted

    var displayName: String {
        switch self {
        case .added: "Added"
        case .modified: "Modified"
        case .deleted: "Deleted"
        case .renamed: "Renamed"
        case .conflicted: "Conflicted"
        }
    }
}

nonisolated struct ChangedFile: Hashable, Sendable {
    let path: String
    var state: FileState
    var kind: ChangeKind
    var oldPath: String?
    /// True when the file is in the branch commit *and* has further uncommitted edits.
    var alsoCommitted = false
    var modified: Date?
    var size: Int64?

    var name: String { (path as NSString).lastPathComponent }
    var directory: String { (path as NSString).deletingLastPathComponent }
}

nonisolated enum UploadState: Sendable {
    case nothingToUpload    // no committed changes on this branch yet
    case notUploaded        // never pushed
    case uploaded           // server matches local
    case changedSinceUpload // local commit differs from what's on the server
}

nonisolated struct BranchInfo: Hashable, Sendable {
    let name: String
    let lastCommitDate: Date?
}

/// Everything the repo window shows, captured at one moment.
nonisolated struct RepoSnapshot: Sendable {
    var currentBranch: String?          // nil when HEAD is detached
    var mainBranch: String
    var mainRef: String                 // usually origin/main
    var branches: [BranchInfo]          // local branches except main
    var files: [ChangedFile]
    var uploadState: UploadState
    var mainAheadCount: Int             // changes on main the current branch doesn't have yet
    var lastFetch: Date?
    var hasRemote: Bool

    var isOnMain: Bool { currentBranch == mainBranch }
    var uncommittedCount: Int { files.filter { $0.state == .uncommitted }.count }
    var committedCount: Int { files.filter { $0.state == .committed || $0.alsoCommitted }.count }
}

/// Builds a RepoSnapshot from read-only git commands.
nonisolated enum StatusLoader {
    @concurrent
    static func load(_ git: GitRunner) async throws -> RepoSnapshot {
        try await git.run(["rev-parse", "--git-dir"])

        let currentBranch = await git.runAllowingFailure(["symbolic-ref", "--short", "-q", "HEAD"]).trimmedOutput
        let hasRemote = !(await git.runAllowingFailure(["remote"]).trimmedOutput.isEmpty)
        let (mainBranch, mainRef) = await detectMain(git, currentBranch: currentBranch)

        // Local branches, newest first. (Most-recently-used ordering comes later.)
        let branchOutput = await git.runAllowingFailure([
            "for-each-ref", "--sort=-committerdate", "--format=%(refname:short)%00%(committerdate:unix)", "refs/heads",
        ]).output
        let branches = branchOutput.split(separator: "\n").compactMap { line -> BranchInfo? in
            let parts = line.split(separator: "\0", omittingEmptySubsequences: false)
            guard let name = parts.first.map(String.init), name != mainBranch else { return nil }
            let date = parts.count > 1 ? Double(parts[1]).map { Date(timeIntervalSince1970: $0) } : nil
            return BranchInfo(name: name, lastCommitDate: date)
        }

        let hasHead = await git.runAllowingFailure(["rev-parse", "--verify", "-q", "HEAD"]).exitCode == 0
        var filesByPath: [String: ChangedFile] = [:]

        // Committed: everything the branch changed relative to where it split from main.
        var base: String?
        if hasHead {
            base = await git.runAllowingFailure(["merge-base", "HEAD", mainRef]).trimmedOutput
            if let b = base, !b.isEmpty {
                let diff = await git.runAllowingFailure(["diff", "--name-status", "-z", "-M", b, "HEAD"]).output
                for file in parseNameStatus(diff) { filesByPath[file.path] = file }
            }
        }

        // Uncommitted: everything on disk that differs from the branch commit.
        let status = try await git.run(["status", "--porcelain=v2", "-z", "--untracked-files=all"]).output
        for var file in parseStatus(status) {
            if let committed = filesByPath[file.path] {
                file.alsoCommitted = true
                if committed.kind == .added && file.kind == .modified { file.kind = .added }
            }
            filesByPath[file.path] = file
        }

        // File dates and sizes for display.
        let fm = FileManager.default
        var files = Array(filesByPath.values)
        for index in files.indices {
            let fullPath = git.repoURL.appendingPathComponent(files[index].path).path
            if let attrs = try? fm.attributesOfItem(atPath: fullPath) {
                files[index].modified = attrs[.modificationDate] as? Date
                files[index].size = (attrs[.size] as? NSNumber)?.int64Value
            }
        }
        files.sort { $0.path.localizedStandardCompare($1.path) == .orderedAscending }

        // Upload state for the current branch.
        let hasCommittedChanges = filesByPath.values.contains { $0.state == .committed || $0.alsoCommitted }
        var uploadState = UploadState.nothingToUpload
        if hasHead, hasCommittedChanges {
            let upstream = await git.runAllowingFailure(["rev-parse", "--verify", "-q", "@{upstream}"]).trimmedOutput
            let head = await git.runAllowingFailure(["rev-parse", "HEAD"]).trimmedOutput
            uploadState = upstream.isEmpty ? .notUploaded : (upstream == head ? .uploaded : .changedSinceUpload)
        }

        var mainAhead = 0
        if hasHead {
            mainAhead = Int(await git.runAllowingFailure(["rev-list", "--count", "HEAD..\(mainRef)"]).trimmedOutput) ?? 0
        }

        let gitDir = await git.runAllowingFailure(["rev-parse", "--absolute-git-dir"]).trimmedOutput
        let fetchHead = (gitDir as NSString).appendingPathComponent("FETCH_HEAD")
        let lastFetch = (try? fm.attributesOfItem(atPath: fetchHead))?[.modificationDate] as? Date

        return RepoSnapshot(
            currentBranch: currentBranch.isEmpty ? nil : currentBranch,
            mainBranch: mainBranch,
            mainRef: mainRef,
            branches: branches,
            files: files,
            uploadState: uploadState,
            mainAheadCount: mainAhead,
            lastFetch: lastFetch,
            hasRemote: hasRemote
        )
    }

    /// Figures out which branch is "main": origin/HEAD, else main/master, else the current branch.
    private static func detectMain(_ git: GitRunner, currentBranch: String) async -> (name: String, ref: String) {
        let originHead = await git.runAllowingFailure(["symbolic-ref", "--short", "-q", "refs/remotes/origin/HEAD"]).trimmedOutput
        if originHead.hasPrefix("origin/") {
            return (String(originHead.dropFirst("origin/".count)), originHead)
        }
        for candidate in ["main", "master"] {
            if await git.runAllowingFailure(["rev-parse", "--verify", "-q", "refs/remotes/origin/\(candidate)"]).exitCode == 0 {
                return (candidate, "origin/\(candidate)")
            }
            if await git.runAllowingFailure(["rev-parse", "--verify", "-q", "refs/heads/\(candidate)"]).exitCode == 0 {
                return (candidate, candidate)
            }
        }
        let fallback = currentBranch.isEmpty ? "main" : currentBranch
        return (fallback, fallback)
    }

    /// Parses `git diff --name-status -z` output into committed files.
    static func parseNameStatus(_ output: String) -> [ChangedFile] {
        var tokens = output.split(separator: "\0", omittingEmptySubsequences: true).map(String.init)[...]
        var files: [ChangedFile] = []
        while let status = tokens.popFirst() {
            guard let code = status.first else { continue }
            switch code {
            case "R", "C":
                guard let old = tokens.popFirst(), let new = tokens.popFirst() else { break }
                files.append(ChangedFile(path: new, state: .committed, kind: code == "R" ? .renamed : .added, oldPath: old))
            default:
                guard let path = tokens.popFirst() else { break }
                let kind: ChangeKind = switch code {
                case "A": .added
                case "D": .deleted
                case "U": .conflicted
                default: .modified
                }
                files.append(ChangedFile(path: path, state: .committed, kind: kind))
            }
        }
        return files
    }

    /// Parses `git status --porcelain=v2 -z` output into uncommitted files.
    /// Staged and unstaged changes are treated the same: the app never uses the staging area.
    static func parseStatus(_ output: String) -> [ChangedFile] {
        var tokens = output.split(separator: "\0", omittingEmptySubsequences: true).map(String.init)[...]
        var files: [ChangedFile] = []
        while let entry = tokens.popFirst() {
            guard let type = entry.first else { continue }
            switch type {
            case "1":
                let parts = entry.split(separator: " ", maxSplits: 8, omittingEmptySubsequences: false)
                guard parts.count == 9 else { continue }
                files.append(ChangedFile(path: String(parts[8]), state: .uncommitted, kind: kind(forXY: parts[1])))
            case "2":
                let parts = entry.split(separator: " ", maxSplits: 9, omittingEmptySubsequences: false)
                let oldPath = tokens.popFirst()
                guard parts.count == 10 else { continue }
                files.append(ChangedFile(path: String(parts[9]), state: .uncommitted, kind: .renamed, oldPath: oldPath))
            case "u":
                let parts = entry.split(separator: " ", maxSplits: 10, omittingEmptySubsequences: false)
                guard parts.count == 11 else { continue }
                files.append(ChangedFile(path: String(parts[10]), state: .uncommitted, kind: .conflicted))
            case "?":
                files.append(ChangedFile(path: String(entry.dropFirst(2)), state: .uncommitted, kind: .added))
            default:
                continue
            }
        }
        return files
    }

    private static func kind(forXY xy: Substring) -> ChangeKind {
        if xy.contains("D") { return .deleted }
        if xy.contains("A") { return .added }
        if xy.contains("R") { return .renamed }
        return .modified
    }
}
