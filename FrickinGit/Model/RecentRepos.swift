import Foundation

/// Remembers recently opened repos and which ones were open at quit.
enum RecentRepos {
    private static let recentKey = "RecentRepos"
    private static let openKey = "OpenRepos"
    private static let limit = 10

    static var recent: [URL] {
        urls(forKey: recentKey).filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func noteOpened(_ url: URL) {
        var paths = (UserDefaults.standard.stringArray(forKey: recentKey) ?? []).filter { $0 != url.path }
        paths.insert(url.path, at: 0)
        UserDefaults.standard.set(Array(paths.prefix(limit)), forKey: recentKey)
    }

    static func clearRecent() {
        UserDefaults.standard.removeObject(forKey: recentKey)
    }

    static var openAtQuit: [URL] {
        get { urls(forKey: openKey) }
        set { UserDefaults.standard.set(newValue.map(\.path), forKey: openKey) }
    }

    private static func urls(forKey key: String) -> [URL] {
        (UserDefaults.standard.stringArray(forKey: key) ?? []).map { URL(fileURLWithPath: $0, isDirectory: true) }
    }
}
