import AppKit

/// The repo's overall situation, shown as the color of the window header.
enum RepoMood: Equatable {
    case caughtUp
    case uncommitted(Int)
    case notUploaded
    case conflict
    case problem

    init(snapshot: RepoSnapshot?, error: Error?) {
        guard error == nil else { self = .problem; return }
        guard let snapshot else { self = .caughtUp; return }
        if snapshot.files.contains(where: { $0.kind == .conflicted }) {
            self = .conflict
        } else if snapshot.uncommittedCount > 0 {
            self = .uncommitted(snapshot.uncommittedCount)
        } else if !snapshot.isOnMain, snapshot.uploadState == .notUploaded || snapshot.uploadState == .changedSinceUpload {
            self = .notUploaded
        } else {
            self = .caughtUp
        }
    }

    var title: String {
        switch self {
        case .caughtUp: "All caught up"
        case .uncommitted(let count): "\(count) uncommitted"
        case .notUploaded: "Ready to upload"
        case .conflict: "Conflict"
        case .problem: "Something's wrong"
        }
    }

    var symbol: String {
        switch self {
        case .caughtUp: "checkmark.seal.fill"
        case .uncommitted: "pencil.circle.fill"
        case .notUploaded: "arrow.up.circle.fill"
        case .conflict, .problem: "exclamationmark.triangle.fill"
        }
    }

    /// Matches the file-list dots: orange = uncommitted, blue = committed.
    var color: NSColor {
        switch self {
        case .caughtUp: .systemTeal
        case .uncommitted: .systemOrange
        case .notUploaded: .systemBlue
        case .conflict, .problem: .systemRed
        }
    }
}

enum Theme {
    /// SF Rounded: friendlier than the system font, and a quiet "this isn't Finder" cue.
    static func rounded(_ size: CGFloat, _ weight: NSFont.Weight = .regular) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        guard let descriptor = base.fontDescriptor.withDesign(.rounded) else { return base }
        return NSFont(descriptor: descriptor, size: size) ?? base
    }

    /// Header band gradient for a mood, as (top, bottom) colors that adapt to light/dark mode.
    static func bandColors(for mood: RepoMood) -> (top: NSColor, bottom: NSColor) {
        let base = mood.color
        func tint(light: CGFloat, dark: CGFloat) -> NSColor {
            NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                let background = NSColor.windowBackgroundColor.usingColorSpace(.sRGB) ?? .windowBackgroundColor
                let resolved = base.usingColorSpace(.sRGB) ?? base
                return background.blended(withFraction: isDark ? dark : light, of: resolved) ?? resolved
            }
        }
        return (tint(light: 0.42, dark: 0.50), tint(light: 0.22, dark: 0.28))
    }
}
