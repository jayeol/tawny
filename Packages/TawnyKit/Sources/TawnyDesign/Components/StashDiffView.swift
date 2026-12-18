import SwiftUI

/// The side panel's header over a stash diff (Phase 15).
public struct StashHeader: View {
    let ref: String
    let isDisabled: Bool
    let onPop: () -> Void
    let onApply: () -> Void
    let onDrop: () -> Void
    let onClose: () -> Void
    let layout: DiffLayout?
    let onToggleLayout: () -> Void

    public init(
        ref: String,
        isDisabled: Bool = false,
        onPop: @escaping () -> Void = {},
        onApply: @escaping () -> Void = {},
        onDrop: @escaping () -> Void = {},
        onClose: @escaping () -> Void = {},
        layout: DiffLayout? = nil,
        onToggleLayout: @escaping () -> Void = {}
    ) {
        self.ref = ref
        self.isDisabled = isDisabled
        self.onPop = onPop
        self.onApply = onApply
        self.onDrop = onDrop
        self.onClose = onClose
        self.layout = layout
        self.onToggleLayout = onToggleLayout
    }

    public var body: some View {
        HStack(spacing: TawnySpace.s8) {
            Image(systemName: "archivebox")
                .font(.system(size: 13))
                .foregroundStyle(TawnyColor.textSecondary)
                .accessibilityHidden(true)
            HStack(spacing: TawnySpace.s4) {
                Text(String(localized: "Stash"))
                    .font(TawnyType.repoName.font)
                    .foregroundStyle(TawnyColor.textPrimary)
                Text(ref)
                    .font(TawnyType.mono.font)
                    .foregroundStyle(TawnyColor.textSecondary)
            }
            Spacer(minLength: TawnySpace.s6)
            TawnyButton(String(localized: "Pop"), size: .small, action: onPop)
                .disabled(isDisabled)
                .accessibilityIdentifier("stash-panel-pop")
            TawnyButton(String(localized: "Apply"), kind: .plain, size: .small, action: onApply)
                .disabled(isDisabled)
                .accessibilityIdentifier("stash-panel-apply")
            TawnyButton(String(localized: "Drop…"), kind: .danger, size: .small, action: onDrop)
                .disabled(isDisabled)
                .accessibilityIdentifier("stash-panel-drop")
            if let layout {
                DiffLayoutButton(layout, action: onToggleLayout)
            }
            TawnyButton(systemImage: "xmark", label: String(localized: "Close"), action: onClose)
                .help(String(localized: "Close (Esc)"))
                .accessibilityIdentifier("stash-panel-close")
        }
        .padding(.horizontal, TawnySpace.s12)
        .padding(.vertical, TawnySpace.s10)
    }
}

/// One file inside a stash diff in the side panel.
public struct StashDiffFileModel: Identifiable, Equatable, Sendable {
    public let path: String
    public let oldPath: String?
    public let status: FileStatus
    public let additions: Int
    public let deletions: Int
    public let rows: [DiffRow]
    public let notice: String?

    public var id: String {
        path
    }

    public init(
        path: String,
        oldPath: String? = nil,
        status: FileStatus,
        additions: Int = 0,
        deletions: Int = 0,
        rows: [DiffRow] = [],
        notice: String? = nil
    ) {
        self.path = path
        self.oldPath = oldPath
        self.status = status
        self.additions = additions
        self.deletions = deletions
        self.rows = rows
        self.notice = notice
    }
}

/// Display model for a stash's diff in the side panel.
public struct StashDiffModel: Equatable, Sendable {
    public let message: String
    public let branch: String?
    public let date: String
    public let untrackedOmitted: Bool
    public let files: [StashDiffFileModel]

    public init(
        message: String,
        branch: String? = nil,
        date: String,
        untrackedOmitted: Bool = false,
        files: [StashDiffFileModel]
    ) {
        self.message = message
        self.branch = branch
        self.date = date
        self.untrackedOmitted = untrackedOmitted
        self.files = files
    }

    var filesTitle: String {
        let count = files.count
        return String(localized: "count.filesChanged", defaultValue: "\(count) \(count == 1 ? "file" : "files") changed")
    }
}

/// Multi-file diff view for a stash in the side panel (Phase 15).
public struct StashDiffView: View {
    let model: StashDiffModel
    let layout: DiffLayout

    public init(_ model: StashDiffModel, layout: DiffLayout = .inline) {
        self.model = model
        self.layout = layout
    }

    public var body: some View {
        GeometryReader { proxy in
            ScrollView([.vertical, .horizontal]) {
                LazyVStack(alignment: .leading, spacing: TawnySpace.s10) {
                    VStack(alignment: .leading, spacing: TawnySpace.s4) {
                        Text(model.message)
                            .font(TawnyType.body.font.weight(.medium))
                            .foregroundStyle(TawnyColor.textPrimary)
                            .textSelection(.enabled)
                            .accessibilityLabel(model.message)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("stash-message")
                        HStack(spacing: TawnySpace.s6) {
                            if let branch = model.branch {
                                Text(String(localized: "On \(String(describing: branch))"))
                                    .font(TawnyType.mono.font)
                                Text("·").accessibilityHidden(true)
                            }
                            Text(model.date)
                            Text("·").accessibilityHidden(true)
                            Text(model.filesTitle)
                        }
                        .font(TawnyType.meta.font)
                        .foregroundStyle(TawnyColor.textSecondary)
                        if model.untrackedOmitted {
                            InlineFeedback(
                                .info,
                                message: String(localized: "Git 2.32 or newer is needed to include untracked files in a stash diff. ")
                                    + String(localized: "Showing tracked files only."),
                                compact: true
                            )
                            .padding(.top, TawnySpace.s4)
                        }
                    }
                    .padding(.horizontal, TawnySpace.s12)
                    .padding(.top, TawnySpace.s10)
                    .frame(minWidth: proxy.size.width, alignment: .leading)

                    ForEach(model.files) { file in
                        VStack(alignment: .leading, spacing: 0) {
                            fileHeader(file, minWidth: proxy.size.width)
                            if let notice = file.notice {
                                Text(notice)
                                    .font(TawnyType.meta.font)
                                    .foregroundStyle(TawnyColor.textSecondary)
                                    .padding(.horizontal, TawnySpace.s12)
                                    .padding(.vertical, TawnySpace.s8)
                            } else if layout == .sideBySide, proxy.size.width >= SideBySideLines.minimumWidth {
                                SideBySideLines(SideBySideRows.make(file.rows), minWidth: proxy.size.width)
                            } else {
                                DiffLines(file.rows, minWidth: proxy.size.width)
                            }
                        }
                    }
                }
                .padding(.bottom, TawnySpace.s12)
                .accessibilityElement(children: .contain)
                .accessibilityLabel(String(localized: "Stash diff"))
            }
            .startsAtTop()
        }
    }

    private func fileHeader(_ file: StashDiffFileModel, minWidth: CGFloat) -> some View {
        HStack(spacing: TawnySpace.s6) {
            StatusMarker(file.status)
            Text(file.oldPath.map { "\($0) → \(file.path)" } ?? file.path)
                .font(TawnyType.path.font)
                .foregroundStyle(TawnyColor.textPrimary)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: TawnySpace.s8)
            if file.additions > 0 || file.deletions > 0 {
                HStack(spacing: TawnySpace.s4) {
                    if file.additions > 0 {
                        Text("+\(file.additions)")
                            .foregroundStyle(TawnyColor.success)
                    }
                    if file.deletions > 0 {
                        Text("−\(file.deletions)")
                            .foregroundStyle(TawnyColor.danger)
                    }
                }
                .font(TawnyType.mono.font)
                .monospacedDigit()
            }
        }
        .padding(.horizontal, TawnySpace.s12)
        .padding(.vertical, TawnySpace.s6)
        .frame(minWidth: minWidth, alignment: .leading)
        .background(TawnyColor.surfaceSecondary)
        .overlay(alignment: .top) {
            Rectangle().fill(TawnyColor.separator).frame(height: 0.5)
        }
        .overlay(alignment: .bottom) {
            Rectangle().fill(TawnyColor.separator).frame(height: 0.5)
        }
    }
}
