import SwiftUI

/// The side panel's header over a diff: status marker, file name and folder (and the old path for a
/// rename), line counts, Open in… and Close.
public struct DiffHeader: View {
    let path: String
    let oldPath: String?
    let status: FileStatus
    let additions: Int?
    let deletions: Int?
    let openTargets: [OpenTarget]
    let onOpen: (OpenTarget) -> Void
    let onClose: () -> Void
    /// A commit's file: back to the commit (Phase 12). `nil` for none.
    let back: (label: String, action: () -> Void)?
    /// Inline or side by side (Phase 21), and what switches it. `nil` for no switch.
    let layout: DiffLayout?
    let onToggleLayout: () -> Void

    /// - Parameter back: Shows a back button first, labelled for VoiceOver and its tooltip ("Back to Commit a1b2c3d").
    public init(
        path: String,
        oldPath: String? = nil,
        status: FileStatus,
        additions: Int?,
        deletions: Int?,
        openTargets: [OpenTarget],
        onOpen: @escaping (OpenTarget) -> Void,
        onClose: @escaping () -> Void,
        back: (label: String, action: () -> Void)? = nil,
        layout: DiffLayout? = nil,
        onToggleLayout: @escaping () -> Void = {}
    ) {
        self.path = path
        self.oldPath = oldPath
        self.status = status
        self.additions = additions
        self.deletions = deletions
        self.openTargets = openTargets
        self.onOpen = onOpen
        self.onClose = onClose
        self.back = back
        self.layout = layout
        self.onToggleLayout = onToggleLayout
    }

    private var file: String {
        path.split(separator: "/").last.map(String.init) ?? path
    }

    private var directory: String {
        guard let slash = path.lastIndex(of: "/") else { return "" }
        return String(path[...slash])
    }

    public var body: some View {
        HStack(spacing: TawnySpace.s8) {
            if let back {
                TawnyButton(systemImage: "chevron.left", label: back.label, action: back.action)
                    .accessibilityIdentifier("diff-back")
                    .padding(.leading, TawnySpace.s8 - TawnySpace.s14)
            }
            StatusMarker(status)
            VStack(alignment: .leading, spacing: 0) {
                Text(file)
                    .font(TawnyType.repoName.font)
                    .foregroundStyle(TawnyColor.textPrimary)
                    .strikethrough(status == .deleted, color: TawnyColor.danger.opacity(0.6))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text(oldPath.map { String(localized: "Renamed from \(String(describing: $0))") } ?? (directory.isEmpty ? String(localized: "Repository root") : directory))
                    .font(TawnyType.meta.font)
                    .foregroundStyle(TawnyColor.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            .help(oldPath.map { "\($0) → \(path)" } ?? path)
            Spacer(minLength: TawnySpace.s8)
            HStack(spacing: TawnySpace.s6) {
                if let additions, additions > 0 {
                    Text("+\(additions)").foregroundStyle(TawnyColor.success)
                }
                if let deletions, deletions > 0 {
                    Text("−\(deletions)").foregroundStyle(TawnyColor.danger)
                }
            }
            .font(TawnyType.mono.font)
            .monospacedDigit()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(countsDescription)
            .accessibilityAddTraits(.isStaticText)
            .accessibilityHidden(countsDescription.isEmpty)
            if let layout {
                DiffLayoutButton(layout, action: onToggleLayout)
            }
            OpenMenuButton(openTargets, onOpen: onOpen)
            TawnyButton(systemImage: "xmark", label: back == nil ? String(localized: "Close Diff") : String(localized: "Close Commit"), action: onClose)
        }
        .padding(.leading, TawnySpace.s14)
        .padding(.trailing, TawnySpace.s8)
        .padding(.vertical, TawnySpace.s10)
        .accessibilityElement(children: .contain)
    }

    private var countsDescription: String {
        [
            additions.flatMap { $0 > 0 ? String(localized: "\(String(describing: $0)) added") : nil },
            deletions.flatMap { $0 > 0 ? String(localized: "\(String(describing: $0)) removed") : nil },
        ].compactMap(\.self).joined(separator: ", ")
    }
}

/// What the side panel shows instead of lines: a binary file, a diff too large to show, a conflict,
/// a submodule, a change of mode only. Says what and why, with what to do next when there is something.
public struct DiffNotice: View {
    let systemImage: String
    let title: String
    let detail: String?
    let openTargets: [OpenTarget]
    let onOpen: (OpenTarget) -> Void

    /// - Parameter openTargets: Offers Open, with a menu of where, when the file is best looked at
    ///   elsewhere (too large, conflicted). Empty for none.
    public init(
        systemImage: String,
        title: String,
        detail: String? = nil,
        openTargets: [OpenTarget] = [],
        onOpen: @escaping (OpenTarget) -> Void = { _ in }
    ) {
        self.systemImage = systemImage
        self.title = title
        self.detail = detail
        self.openTargets = openTargets
        self.onOpen = onOpen
    }

    public var body: some View {
        VStack(spacing: TawnySpace.s8) {
            Image(systemName: systemImage)
                .font(.system(size: 22, weight: .regular))
                .foregroundStyle(TawnyColor.textSecondary)
                .accessibilityHidden(true)
            Text(title)
                .font(TawnyType.repoName.font)
                .foregroundStyle(TawnyColor.textPrimary)
            if let detail {
                Text(detail)
                    .font(TawnyType.body.font)
                    .foregroundStyle(TawnyColor.textSecondary)
            }
            if !openTargets.isEmpty {
                OpenMenuButton(openTargets, style: .labeled, onOpen: onOpen)
                    .padding(.top, TawnySpace.s4)
            }
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: 320)
        .padding(TawnySpace.s16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .contain)
    }
}

/// Switches a diff between inline and side by side (⇧⌘D). Its symbol and name say what it switches to.
public struct DiffLayoutButton: View {
    let layout: DiffLayout
    let action: () -> Void

    public init(_ layout: DiffLayout, action: @escaping () -> Void) {
        self.layout = layout
        self.action = action
    }

    public var body: some View {
        let label = layout == .inline ? String(localized: "Show Side by Side") : String(localized: "Show Inline")
        TawnyButton(systemImage: layout == .inline ? "rectangle.split.2x1" : "rectangle", label: label, action: action)
            .keyboardShortcut("d", modifiers: [.command, .shift])
            .help("\(label) (⇧⌘D)")
            .accessibilityIdentifier("diff-layout")
    }
}
