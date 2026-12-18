import Foundation

/// One row of a diff as `DiffView` draws it. Built by the feature layer from Git's `FileDiff`.
public struct DiffRow: Sendable, Equatable, Identifiable {
    public enum Kind: Sendable, Equatable {
        case context, added, removed
        /// "@@ -7,7 +7,7 @@" in `text`, the enclosing function in `detail`, its first new line in
        /// `newNumber` and how many there are in `newCount`.
        case hunk
        /// "No newline at end of file", after the line it's about.
        case noNewline
    }

    public var id: Int
    public var kind: Kind
    public var oldNumber: Int?
    public var newNumber: Int?
    public var text: String
    public var detail: String
    public var newCount: Int
    /// Shows a ␍ after the text: the line ends in CRLF where others don't.
    public var showsCR: Bool

    public init(
        id: Int,
        kind: Kind,
        oldNumber: Int? = nil,
        newNumber: Int? = nil,
        text: String = "",
        detail: String = "",
        newCount: Int = 0,
        showsCR: Bool = false
    ) {
        self.id = id
        self.kind = kind
        self.oldNumber = oldNumber
        self.newNumber = newNumber
        self.text = text
        self.detail = detail
        self.newCount = newCount
        self.showsCR = showsCR
    }
}

public extension DiffRow {
    /// "Added, line 13: const b = 3". Hunks read their new-side lines: "Lines 7 to 13, in load()".
    var accessibilityLabel: String {
        let text = text.trimmingCharacters(in: .whitespaces).isEmpty ? "blank" : text
        switch kind {
        case .added: return String(localized: "Added, line \(String(describing: newNumber ?? 0)): \(String(describing: text))")
        case .removed: return String(localized: "Removed, line \(String(describing: oldNumber ?? 0)): \(String(describing: text))")
        case .context: return String(localized: "Line \(String(describing: newNumber ?? 0)): \(String(describing: text))")
        case .noNewline: return String(localized: "No newline at end of file")
        case .hunk:
            let first = newNumber ?? 0
            let count = newCount
            let range = count <= 1 ? String(localized: "Line \(String(describing: first))") : String(localized: "Lines \(String(describing: first)) to \(String(describing: first + count - 1))")
            return detail.isEmpty ? range : "\(range), in \(detail)"
        }
    }
}
