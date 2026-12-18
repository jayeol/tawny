import SwiftUI
import TawnyDesign
import TawnyGit

/// Right pane of the full graph window: selected commit's message, metadata, files, and file diffs.
/// Reuses `CommitHeader`, `CommitDetailView`, `DiffHeader`, and `DiffView` from Phases 11–12.
struct GraphDetailPane: View {
    let model: GraphModel
    var settings: AppSettings?

    /// A file side by side needs room for two columns; drag the divider to make the pane wider.
    private var isWide: Bool {
        model.openFile != nil && settings?.diffLayout == .sideBySide
    }

    var body: some View {
        VStack(spacing: 0) {
            if let file = model.openFile {
                fileDiffView(file)
            } else {
                commitDetailView
            }
        }
        // The split view keeps a pane's width once laid out, so side by side raises the minimum.
        .frame(
            minWidth: isWide ? SideBySideLines.minimumWidth : 280,
            idealWidth: isWide ? 680 : 340,
            maxWidth: isWide ? 1000 : 420,
            maxHeight: .infinity,
            alignment: .top
        )
        .background(TawnyColor.surface)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("graph-detail-pane")
    }

    @ViewBuilder
    private var commitDetailView: some View {
        if let hash = model.selectedHash {
            let shortHash = model.detailState.detail?.shortHash ?? String(hash.prefix(7))
            CommitHeader(
                shortHash: shortHash,
                isPushed: true,
                webName: model.webRemote?.host.name,
                revert: model.revertAvailability,
                isReverting: model.isReverting,
                onCopy: { model.copySelectedHash() },
                onOpenWeb: { model.openSelectedOnWeb() },
                onRevert: { model.revertSelectedCommit() },
                onClose: { model.selectCommit(nil) }
            )
            separator
            switch model.detailState {
            case .idle, .loading:
                DelayedSpinner(label: String(localized: "Loading the commit"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case let .failed(message):
                DiffNotice(systemImage: "exclamationmark.triangle", title: String(localized: "Couldn’t show the commit"), detail: message)
            case let .loaded(detail):
                CommitDetailView(
                    CommitPresentation.model(detail, isPushed: true),
                    focusRequests: 0,
                    focusedFile: model.lastFile,
                    onSelect: { model.showCommitFile($0) },
                    onLeave: {},
                    notice: {
                        if let error = model.revertError {
                            let copy = ErrorCopy(error, action: .revert)
                            InlineFeedback(.error, title: copy.title, message: copy.message, details: error.technicalDetails)
                                .accessibilityIdentifier("graph-revert-error")
                        }
                    }
                )
                .id(hash)
                .accessibilityIdentifier("graph-commit-detail")
            }
        } else {
            VStack(spacing: TawnySpace.s4) {
                Text(String(localized: "Select a commit"))
                    .font(TawnyType.body.font.weight(.medium))
                    .foregroundStyle(TawnyColor.textPrimary)
                Text(String(localized: "Choose any commit in the graph to inspect its message and changed files."))
                    .font(TawnyType.meta.font)
                    .foregroundStyle(TawnyColor.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(TawnySpace.s16)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func fileDiffView(_ file: GraphModel.OpenFile) -> some View {
        let shortHash = model.detailState.detail?.shortHash ?? String((model.selectedHash ?? "").prefix(7))
        DiffHeader(
            path: file.file.path,
            oldPath: file.file.oldPath,
            status: FileStatus(rawValue: file.file.kind.rawValue) ?? .modified,
            additions: file.file.additions,
            deletions: file.file.deletions,
            openTargets: [],
            onOpen: { _ in },
            onClose: { model.closeCommitFile() },
            back: (label: String(localized: "Back to Commit \(String(describing: shortHash))"), action: { model.closeCommitFile() }),
            layout: settings?.diffLayout,
            onToggleLayout: { settings?.toggleDiffLayout() }
        )
        separator
        Group {
            switch file.state {
            case .loading:
                DelayedSpinner(label: String(localized: "Loading the diff"))
            case let .failed(message):
                DiffNotice(systemImage: "exclamationmark.triangle", title: String(localized: "Couldn’t show the diff"), detail: message)
            case let .loaded(diff):
                if let notice = DiffPresentation.notice(diff, CommitPresentation.change(file.file)) {
                    DiffNotice(systemImage: notice.systemImage, title: notice.title, detail: notice.detail)
                } else {
                    DiffView(file.rows, layout: settings?.diffLayout ?? .inline, onLeave: { model.closeCommitFile() })
                        .id(file.file.path)
                        .padding(.vertical, TawnySpace.s4)
                        .accessibilityIdentifier("graph-diff-lines")
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var separator: some View {
        Rectangle()
            .fill(TawnyColor.separator)
            .frame(height: 0.5)
    }
}
