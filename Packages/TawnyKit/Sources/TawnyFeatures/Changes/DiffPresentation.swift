import Foundation
import TawnyDesign
import TawnyGit

/// What the side panel shows for a `FileDiff`: rows of lines, or a notice instead of them.
enum DiffPresentation {
    struct Notice: Equatable {
        var systemImage: String
        var title: String
        var detail: String?
        /// Offers Open: the file is better looked at in another app.
        var offersOpen = false
    }

    static func rows(_ hunks: [DiffHunk]) -> [DiffRow] {
        let lines = hunks.lazy.flatMap(\.lines)
        // ␍ only where line endings differ: a file that's CRLF throughout doesn't need it on every line.
        let marksCR = lines.contains { $0.endsWithCR } && !lines.allSatisfy(\.endsWithCR)
        var rows: [DiffRow] = []
        rows.reserveCapacity(hunks.reduce(hunks.count) { $0 + $1.lines.count })
        for hunk in hunks {
            rows.append(DiffRow(
                id: rows.count, kind: .hunk, newNumber: hunk.newStart, text: hunk.range, detail: hunk.context,
                newCount: hunk.newCount
            ))
            for line in hunk.lines {
                let kind: DiffRow.Kind = switch line.kind {
                case .added: .added
                case .removed: .removed
                case .context: .context
                }
                rows.append(DiffRow(
                    id: rows.count, kind: kind, oldNumber: line.oldNumber, newNumber: line.newNumber, text: line.text,
                    showsCR: marksCR && line.endsWithCR
                ))
                if line.noNewlineAtEnd {
                    rows.append(DiffRow(id: rows.count, kind: .noNewline))
                }
            }
        }
        return rows
    }

    /// Over a conflict's columns: the current branch's version on the left, the merged branch's on the right.
    static func conflictTitles(_ sides: ConflictSides) -> (left: String, right: String) {
        (String(localized: "Ours · \(String(describing: sides.ours))"), String(localized: "Theirs · \(String(describing: sides.theirs))"))
    }

    /// `nil` when there are lines to show.
    static func notice(_ diff: FileDiff, _ change: FileChange) -> Notice? {
        switch diff.content {
        case let .text(hunks):
            hunks.isEmpty ? noLines(diff) : nil
        case let .binary(oldSize, newSize):
            Notice(systemImage: "doc.richtext", title: String(localized: "Binary file"), detail: sizes(oldSize, newSize), offersOpen: newSize != nil)
        case .tooLarge:
            Notice(
                systemImage: "text.alignleft",
                title: String(localized: "This diff is too large to show here"),
                detail: lineCount(change).map { "\($0) changed." } ?? String(localized: "Open the file to see what changed."),
                offersOpen: change.kind != .deleted
            )
        case .conflicted:
            conflictNotice(change)
        case let .submodule(oldCommit, newCommit, isDirty):
            Notice(systemImage: "shippingbox", title: String(localized: "Submodule"), detail: submodule(oldCommit, newCommit, isDirty))
        }
    }

    /// A conflict with one side deleted: there's only one version, so nothing to compare.
    private static func conflictNotice(_ change: FileChange) -> Notice {
        switch change.conflict {
        case .deletedByUs?, .addedByThem?:
            Notice(
                systemImage: "exclamationmark.triangle",
                title: String(localized: "Deleted on the current branch, changed on the other"),
                detail: String(localized: "Keep Theirs to keep the file, or Keep Ours to delete it."),
                offersOpen: true
            )
        case .deletedByThem?, .addedByUs?:
            Notice(
                systemImage: "exclamationmark.triangle",
                title: String(localized: "Deleted on the merged branch, changed on this one"),
                detail: String(localized: "Keep Ours to keep the file, or Keep Theirs to delete it."),
                offersOpen: true
            )
        case .bothDeleted?:
            Notice(
                systemImage: "exclamationmark.triangle",
                title: String(localized: "Deleted on both sides"),
                detail: String(localized: "Mark it resolved to delete it.")
            )
        default:
            Notice(
                systemImage: "exclamationmark.triangle",
                title: String(localized: "Resolve the conflict in your editor"),
                detail: String(localized: "Then come back to commit it."),
                offersOpen: true
            )
        }
    }

    private static func noLines(_ diff: FileDiff) -> Notice {
        if diff.modeChanged, let old = diff.oldMode, let new = diff.newMode {
            let executable = { (mode: String) in mode == "100755" }
            let change = executable(new) ? String(localized: "Now executable") : executable(old) ? String(localized: "No longer executable") : String(localized: "Changed")
            return Notice(systemImage: "lock.open", title: String(localized: "Only the file mode changed"), detail: "\(change) (\(old) → \(new))")
        }
        if diff.isNew {
            return Notice(systemImage: "doc", title: String(localized: "Empty file"), detail: String(localized: "It has no lines yet."))
        }
        if diff.isDeleted {
            return Notice(systemImage: "doc", title: String(localized: "Empty file deleted"))
        }
        return Notice(
            systemImage: "doc",
            title: String(localized: "No changes to show"),
            detail: String(localized: "The file’s content is the same as in the last commit.")
        )
    }

    static func sizes(_ old: Int?, _ new: Int?) -> String? {
        let format = { (bytes: Int) in ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file) }
        return switch (old, new) {
        case let (old?, new?): "\(format(old)) → \(format(new))"
        case let (nil, new?): String(localized: "New, \(String(describing: format(new)))")
        case let (old?, nil): String(localized: "Deleted, was \(String(describing: format(old)))")
        case (nil, nil): nil
        }
    }

    private static func lineCount(_ change: FileChange) -> String? {
        guard change.additions != nil || change.deletions != nil else { return nil }
        let lines = (change.additions ?? 0) + (change.deletions ?? 0)
        return "\(lines.formatted()) \(lines == 1 ? "line" : "lines")"
    }

    private static func submodule(_ old: String?, _ new: String?, _ isDirty: Bool) -> String {
        let short = { (hash: String) in String(hash.prefix(7)) }
        var parts: [String] = []
        if let old, let new, old != new {
            parts.append(String(localized: "Commit \(String(describing: short(old))) → \(String(describing: short(new)))"))
        } else if let new, old == nil {
            parts.append(String(localized: "Added at commit \(String(describing: short(new)))"))
        }
        if isDirty {
            parts.append(String(localized: "Its own files changed too: commit those inside the submodule."))
        }
        return parts.isEmpty ? String(localized: "Points at the same commit.") : parts.joined(separator: "\n")
    }
}
