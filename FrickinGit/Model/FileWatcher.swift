import CoreServices
import Foundation

/// Watches a folder tree with FSEvents and calls `onChange` (debounced, on the main thread).
/// Ignores churn inside .git that doesn't affect what the window shows.
final class FileWatcher {
    private var stream: FSEventStreamRef?
    private let onChange: () -> Void

    private static let ignoredGitPaths = ["/.git/objects", "/.git/logs", "/.git/lfs", "/.git/hooks"]

    init(url: URL, latency: TimeInterval = 0.4, onChange: @escaping () -> Void) {
        self.onChange = onChange

        var context = FSEventStreamContext(
            version: 0,
            info: Unmanaged.passUnretained(self).toOpaque(),
            retain: nil, release: nil, copyDescription: nil
        )
        let callback: FSEventStreamCallback = { _, info, count, paths, _, _ in
            guard let info else { return }
            let pathArray = Unmanaged<CFArray>.fromOpaque(paths).takeUnretainedValue() as? [String] ?? []
            MainActor.assumeIsolated {
                Unmanaged<FileWatcher>.fromOpaque(info).takeUnretainedValue().handle(paths: pathArray)
            }
        }
        stream = FSEventStreamCreate(
            nil, callback, &context,
            [url.path] as CFArray,
            FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
            latency,
            FSEventStreamCreateFlags(kFSEventStreamCreateFlagUseCFTypes | kFSEventStreamCreateFlagNoDefer)
        )
        if let stream {
            FSEventStreamSetDispatchQueue(stream, .main)
            FSEventStreamStart(stream)
        }
    }

    deinit {
        if let stream {
            FSEventStreamStop(stream)
            FSEventStreamInvalidate(stream)
            FSEventStreamRelease(stream)
        }
    }

    private func handle(paths: [String]) {
        let relevant = paths.contains { path in
            !Self.ignoredGitPaths.contains { path.contains($0) }
        }
        if relevant { onChange() }
    }
}
