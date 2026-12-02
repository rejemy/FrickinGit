import AppKit

/// Shared formatters and plain-English wording for the UI.
enum Formatting {
    static let fileDate: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        formatter.doesRelativeDateFormatting = true
        return formatter
    }()

    static let byteCount: ByteCountFormatter = {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter
    }()

    static let relative: RelativeDateTimeFormatter = {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter
    }()

    static func ago(_ date: Date) -> String {
        if Date().timeIntervalSince(date) < 60 { return "just now" }
        return relative.localizedString(for: date, relativeTo: Date())
    }

    static func plural(_ count: Int, _ singular: String, _ plural: String? = nil) -> String {
        "\(count) \(count == 1 ? singular : (plural ?? singular + "s"))"
    }

    static func stateName(_ file: ChangedFile) -> String {
        file.state == .committed ? "Committed" : "Uncommitted"
    }

    static func stateColor(_ file: ChangedFile) -> NSColor {
        file.state == .committed ? .systemBlue : .systemOrange
    }

    /// One plain sentence describing a file, for the footer.
    static func describe(_ file: ChangedFile) -> String {
        if file.kind == .conflicted {
            return "This file has a conflict that needs to be sorted out."
        }
        switch file.state {
        case .committed:
            switch file.kind {
            case .added: return "New file, committed to this branch."
            case .deleted: return "Deleted, and the deletion is committed to this branch."
            case .renamed: return "Renamed from \(file.oldPath ?? "?"), committed to this branch."
            default: return "Changed and committed to this branch."
            }
        case .uncommitted:
            let again = file.alsoCommitted ? " You've changed it again since your last commit." : ""
            switch file.kind {
            case .added: return "New file, not committed yet." + again
            case .deleted: return "You deleted this, not committed yet." + again
            case .renamed: return "Renamed from \(file.oldPath ?? "?"), not committed yet." + again
            default: return file.alsoCommitted
                ? "You've changed this again since your last commit."
                : "You changed this and haven't committed it yet."
            }
        }
    }

    static func uploadStateDescription(_ state: UploadState) -> String? {
        switch state {
        case .nothingToUpload: nil
        case .notUploaded: "Not uploaded"
        case .uploaded: "Uploaded"
        case .changedSinceUpload: "Changed since upload"
        }
    }
}
