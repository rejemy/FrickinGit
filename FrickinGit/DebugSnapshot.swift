#if DEBUG
import AppKit

/// Development aid: launch with `-SnapshotTo /path/prefix` and the app writes a PNG of each
/// repo window a moment after launch (prefix-0.png, prefix-1.png…). Lets tooling look at the
/// UI without screen-recording permission.
enum DebugSnapshot {
    static func scheduleIfRequested() {
        // `-DebugAppearance dark|light` forces an appearance for screenshots.
        switch UserDefaults.standard.string(forKey: "DebugAppearance") {
        case "dark": NSApp.appearance = NSAppearance(named: .darkAqua)
        case "light": NSApp.appearance = NSAppearance(named: .aqua)
        default: break
        }
        guard let prefix = UserDefaults.standard.string(forKey: "SnapshotTo") else { return }
        let delay = UserDefaults.standard.double(forKey: "SnapshotDelay")
        DispatchQueue.main.asyncAfter(deadline: .now() + (delay > 0 ? delay : 2.5)) {
            let windows = NSApp.windows.filter { $0.windowController is RepoWindowController && $0.isVisible }
            for (index, window) in windows.enumerated() {
                guard let view = window.contentView?.superview else { continue }
                guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { continue }
                view.cacheDisplay(in: view.bounds, to: rep)
                let url = URL(fileURLWithPath: "\(prefix)-\(index).png")
                try? rep.representation(using: .png, properties: [:])?.write(to: url)
            }
        }
    }
}
#endif
