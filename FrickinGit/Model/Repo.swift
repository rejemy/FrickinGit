import Foundation

/// One open repository. Owns the git runner, watches the folder, and keeps
/// the latest snapshot for the window to display.
final class Repo {
    let url: URL
    let git: GitRunner
    private(set) var snapshot: RepoSnapshot?
    private(set) var lastError: Error?
    /// Called on the main thread whenever `snapshot` or `lastError` changes.
    var onChange: (() -> Void)?

    private var watcher: FileWatcher?
    private var isRefreshing = false
    private var refreshAgain = false

    init(url: URL) {
        self.url = url
        self.git = GitRunner(repoURL: url)
    }

    /// Resolves a folder the user picked to its repository root, or nil if it isn't in a repo.
    static func repositoryRoot(for folder: URL) async -> URL? {
        let result = await GitRunner(repoURL: folder).runAllowingFailure(["rev-parse", "--show-toplevel"])
        guard result.exitCode == 0, !result.trimmedOutput.isEmpty else { return nil }
        return URL(fileURLWithPath: result.trimmedOutput, isDirectory: true).standardizedFileURL
    }

    func startWatching() {
        guard watcher == nil else { return }
        watcher = FileWatcher(url: url) { [weak self] in self?.refresh() }
        refresh()
    }

    func stopWatching() {
        watcher = nil
    }

    /// Reloads status. Coalesces overlapping requests into one follow-up refresh.
    func refresh() {
        if isRefreshing {
            refreshAgain = true
            return
        }
        isRefreshing = true
        Task {
            do {
                snapshot = try await StatusLoader.load(git)
                lastError = nil
            } catch {
                lastError = error
            }
            isRefreshing = false
            onChange?()
            if refreshAgain {
                refreshAgain = false
                refresh()
            }
        }
    }
}
