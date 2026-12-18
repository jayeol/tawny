import SwiftUI
import TawnyCore
import TawnyDesign
import TawnyGit

/// The History tab (spec 7.1): the last 20 commits, newest first, with the lane graph beside them
/// (Phase 16). Unpushed commits are highlighted and a marker shows where the upstream branch is;
/// when the branch has diverged, the incoming commits sit above it in their own lane.
/// A click on a commit, or Space or Return on it, shows its detail in the side panel (Phase 12).
struct HistoryTab: View {
    let model: PopoverModel
    let item: RepoItem
    let focus: FocusState<PopoverFocus?>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: TawnySpace.s8) {
            HStack(spacing: TawnySpace.s6) {
                Text(HistoryPresentation.summary(item.snapshot.status?.branch))
                    .font(TawnyType.meta.font)
                    .foregroundStyle(TawnyColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("history-summary")
                Spacer(minLength: 0)
                SyncButtons(model: model, item: item, prominentOnly: false)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // `RepoWorkspace` loads the history, before this tab shows.
    }

    @ViewBuilder private var content: some View {
        switch model.histories[item.id] {
        case nil, .loading:
            HStack(spacing: TawnySpace.s6) {
                ProgressView().controlSize(.small)
                Text(String(localized: "Loading commits…"))
                    .font(TawnyType.meta.font)
                    .foregroundStyle(TawnyColor.textSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        case let .failed(error):
            InlineFeedback(
                .error,
                title: String(localized: "Couldn’t read the history"),
                message: String(localized: "Git couldn’t list this repository’s commits."),
                details: error.technicalDetails
            ) {
                TawnyButton(String(localized: "Retry"), size: .small) {
                    Task { await model.loadHistory(item.id) }
                }
            }
            .accessibilityIdentifier("history-error")
        case let .loaded(history) where history.commits.isEmpty:
            VStack(spacing: TawnySpace.s2) {
                Text(String(localized: "No commits yet"))
                    .font(TawnyType.body.font.weight(.medium))
                    .foregroundStyle(TawnyColor.textPrimary)
                Text(String(localized: "Make the first commit from the Changes tab."))
                    .font(TawnyType.meta.font)
                    .foregroundStyle(TawnyColor.textSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("history-empty")
        case let .loaded(history):
            let incoming: RepoIncoming? = if case let .loaded(loaded)? = model.incomings[item.id] {
                loaded
            } else {
                nil
            }
            CommitList(
                model: model,
                id: item.id,
                history: history,
                incoming: incoming,
                behind: item.snapshot.behind,
                focus: focus
            )
        }
    }
}

private struct CommitList: View {
    let model: PopoverModel
    let id: UUID
    let history: RepoHistory
    let incoming: RepoIncoming?
    let behind: Int
    let focus: FocusState<PopoverFocus?>.Binding

    var body: some View {
        let rows = HistoryPresentation.rows(history, incoming: incoming, behind: behind)
        let lanes = HistoryPresentation.laneLayout(rows, head: history.commits.first?.hash)
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { row in
                        switch row {
                        case let .commit(commit):
                            CommitLine(
                                model: model,
                                id: id,
                                commit: commit,
                                lane: lanes.placement(commit.hash),
                                now: context.date,
                                focus: focus
                            )
                        case let .incoming(loaded, upstream):
                            HistoryIncomingBlock(
                                model: model,
                                id: id,
                                incoming: loaded,
                                upstream: upstream,
                                lanes: lanes,
                                now: context.date,
                                focus: focus
                            )
                        case let .marker(upstream, incoming):
                            UpstreamMarker(upstream: upstream, incoming: incoming, gutter: lanes.gutter)
                        }
                    }
                }
                // Lines past the last commit run off the bottom of the commits, not through the note below.
                .graphLanes(lanes)
                HStack(spacing: TawnySpace.s6) {
                    if history.commits.count >= PopoverModel.historyLimit {
                        Text(String(localized: "Showing the last \(String(describing: PopoverModel.historyLimit)) commits."))
                            .font(TawnyType.meta.font)
                            .foregroundStyle(TawnyColor.textTertiary)
                    }
                    Spacer(minLength: 0)
                    Button(String(localized: "Open Full Graph")) {
                        model.openGraph(id)
                    }
                    .buttonStyle(.plain)
                    .font(TawnyType.label.font)
                    .foregroundStyle(TawnyColor.accentText)
                    .help(String(localized: "Open Full Graph (⇧⌘G)"))
                    .accessibilityIdentifier("open-full-graph")
                }
                .padding(.horizontal, TawnySpace.s6)
                .padding(.top, TawnySpace.s6)
            }
            .padding(.horizontal, -TawnySpace.s6)
            .accessibilityElement(children: .contain)
            .accessibilityLabel(String(localized: "Commits"))
            .accessibilityIdentifier("commit-list")
        }
    }
}

/// One commit: its node in the graph, the subject, author and hash, and its age. Unpushed commits
/// get the accent dot, a tinted row and a "Not pushed" label, so the state doesn't rely on colour alone.
private struct CommitLine: View {
    let model: PopoverModel
    let id: UUID
    let commit: Commit
    let lane: GraphLane.Placement?
    let now: Date
    let focus: FocusState<PopoverFocus?>.Binding
    @State private var isHovered = false
    /// A click focuses the row too, but the ring is for keyboard focus only (like `:focus-visible`).
    @State private var focusedByPointer = false

    private var isOpen: Bool {
        model.isCommitOpen(id, commit.hash)
    }

    private var isFocused: Bool {
        focus.wrappedValue == .commit(id, commit.hash)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: TawnySpace.s8) {
            dot
            VStack(alignment: .leading, spacing: 1) {
                Text(commit.subject)
                    .font(TawnyType.body.font)
                    .foregroundStyle(TawnyColor.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                HStack(spacing: TawnySpace.s4) {
                    Text(commit.authorName)
                        .lineLimit(1)
                    Text("·").accessibilityHidden(true)
                    Text(commit.shortHash)
                        .font(TawnyType.mono.font)
                    if !commit.isPushed {
                        Text(String(localized: "Not pushed"))
                            .font(TawnyType.label.font)
                            .foregroundStyle(TawnyColor.accentText)
                    }
                }
                .font(TawnyType.meta.font)
                .foregroundStyle(TawnyColor.textSecondary)
            }
            Spacer(minLength: TawnySpace.s6)
            Text(HistoryPresentation.age(commit.date, now: now))
                .font(TawnyType.meta.font.monospacedDigit())
                .foregroundStyle(TawnyColor.textSecondary)
        }
        .padding(.horizontal, TawnySpace.s6)
        .padding(.vertical, TawnySpace.s4)
        .background(background, in: RoundedRectangle(cornerRadius: TawnyRadius.xs))
        .overlay(alignment: .leading) {
            // The open commit: a bar as well as the fill, so the fill isn't the only cue.
            if isOpen {
                Capsule().fill(TawnyColor.accent).frame(width: 2.5).padding(.vertical, TawnySpace.s4)
            }
        }
        .tawnyFocusRing(isFocused && !focusedByPointer, cornerRadius: TawnyRadius.xs, inset: 0)
        .contentShape(Rectangle())
        .onTapGesture {
            focusedByPointer = true
            focus.wrappedValue = .commit(id, commit.hash)
            model.toggleCommit(id, commit.hash)
        }
        .onChange(of: isFocused) { _, focused in
            if !focused {
                focusedByPointer = false
            }
        }
        .trackingHover($isHovered)
        .help(tooltip)
        .contextMenu {
            Button(isOpen ? String(localized: "Hide Details") : String(localized: "Show Details"), systemImage: "sidebar.right") {
                model.toggleCommit(id, commit.hash)
            }
            Button(String(localized: "Copy Commit Hash"), systemImage: "doc.on.doc") { model.copyCommitHash(commit) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HistoryPresentation.accessibilityLabel(commit, now: now))
        .accessibilityAddTraits(isOpen ? [.isStaticText, .isSelected] : .isStaticText)
        .accessibilityAction(named: isOpen ? String(localized: "Hide Details") : String(localized: "Show Details")) { model.toggleCommit(id, commit.hash) }
        .accessibilityAction(named: String(localized: "Copy Commit Hash")) { model.copyCommitHash(commit) }
        .accessibilityIdentifier("commit-row-\(commit.shortHash)")
        .focusable()
        .focused(focus, equals: .commit(id, commit.hash))
        .focusEffectDisabled()
        .onKeyPress(keys: [.space, .return]) { _ in
            model.toggleCommit(id, commit.hash)
            return .handled
        }
        .id(PopoverFocus.commit(id, commit.hash))
    }

    private var tooltip: String {
        let date = commit.date.formatted(date: .abbreviated, time: .shortened)
        return "\(commit.subject)\n\(commit.shortHash) · \(commit.authorName) · \(date)"
    }

    private var dot: some View {
        Group {
            if let lane {
                GraphLaneNode(id: commit.hash, placement: lane, style: commit.isPushed ? .pushed : .unpushed)
            } else {
                CommitDot(commit.isPushed ? .pushed : .unpushed)
            }
        }
        // Sit on the subject's baseline rather than the row's centre.
        .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 0.5 }
    }

    private var background: Color {
        if isOpen {
            return TawnyColor.accentFill
        }
        if isHovered {
            return TawnyColor.fillHover
        }
        return commit.isPushed ? .clear : TawnyColor.accentFill
    }
}

/// "origin/main" between the commits only you have and the ones the remote has too. When the
/// remote has commits you haven't pulled, it shows how many ("↓ 3").
private struct UpstreamMarker: View {
    let upstream: String
    let incoming: Int
    /// Room for the graph's lines on the left, so they pass beside the marker, not through it.
    let gutter: CGFloat

    var body: some View {
        HStack(spacing: TawnySpace.s6) {
            HStack(spacing: TawnySpace.s4) {
                Image(systemName: "cloud")
                    .font(.system(size: 9, weight: .semibold))
                Text(upstream)
                    .font(TawnyType.mono.font)
                    .lineLimit(1)
                    .truncationMode(.middle)
                if incoming > 0 {
                    Text("↓\(incoming)")
                        .font(TawnyType.label.font.monospacedDigit())
                }
            }
            .foregroundStyle(TawnyColor.textSecondary)
            .padding(.horizontal, TawnySpace.s6)
            .frame(height: 18)
            .background(TawnyColor.neutralFill, in: Capsule())
            .layoutPriority(1)
            Rectangle()
                .fill(TawnyColor.separator)
                .frame(height: 0.5)
                .frame(minWidth: TawnySpace.s16)
        }
        .padding(.leading, TawnySpace.s6 + gutter)
        .padding(.trailing, TawnySpace.s6)
        .padding(.vertical, TawnySpace.s4)
        .help(description)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(description)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityIdentifier("upstream-marker")
    }

    private var description: String {
        guard incoming > 0 else { return String(localized: "\(String(describing: upstream)) is here. Commits above it aren’t pushed yet.") }
        let commits = OverviewPresentation.countLabel(incoming, "commit")
        return String(localized: "\(String(describing: upstream)) has \(String(describing: commits)) you don’t have yet. Commits below this line are on it too.")
    }
}

/// Incoming commits set apart above the upstream marker in History (Phase 13).
private struct HistoryIncomingBlock: View {
    let model: PopoverModel
    let id: UUID
    let incoming: RepoIncoming
    let upstream: String
    let lanes: LaneLayout
    let now: Date
    let focus: FocusState<PopoverFocus?>.Binding

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: TawnySpace.s4) {
                Image(systemName: "arrow.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(TawnyColor.info)
                Text(String(localized: "\(String(describing: incoming.totalCount)) incoming on \(String(describing: upstream))"))
                    .font(TawnyType.meta.font.weight(.medium))
                    .foregroundStyle(TawnyColor.textSecondary)
                Spacer(minLength: 0)
            }
            .padding(.leading, TawnySpace.s6 + lanes.gutter)
            .padding(.trailing, TawnySpace.s6)
            .padding(.top, TawnySpace.s6)
            .padding(.bottom, TawnySpace.s2)
            ForEach(incoming.commits) { commit in
                IncomingCommitRow(
                    IncomingPresentation.rowModel(commit, now: now),
                    isSelected: model.isCommitOpen(id, commit.hash),
                    showsTag: true,
                    lane: lanes.placement(commit.hash),
                    onSelect: { model.toggleCommit(id, commit.hash) },
                    onCopyHash: { model.copyCommitHash(commit) }
                )
                .focused(focus, equals: .commit(id, commit.hash))
                .id(PopoverFocus.commit(id, commit.hash))
                .accessibilityIdentifier("commit-row-\(commit.shortHash)")
            }
            if incoming.totalCount > incoming.commits.count {
                Text(String(localized: "and \(String(describing: incoming.totalCount - incoming.commits.count)) more"))
                    .font(TawnyType.meta.font)
                    .foregroundStyle(TawnyColor.textSecondary)
                    .padding(.leading, TawnySpace.s6 + lanes.gutter)
                    .padding(.trailing, TawnySpace.s6)
                    .padding(.vertical, TawnySpace.s4)
            }
        }
        .padding(.bottom, TawnySpace.s4)
        .background(
            TawnyColor.infoFill.opacity(IncomingCommitRow.containerTintOpacity),
            in: RoundedRectangle(cornerRadius: TawnyRadius.sm)
        )
        .overlay(
            RoundedRectangle(cornerRadius: TawnyRadius.sm)
                .strokeBorder(TawnyColor.info.opacity(0.2), lineWidth: 0.5)
        )
        // As wide as the commit rows, so its nodes sit in the same lanes as theirs.
        .padding(.vertical, TawnySpace.s2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("history-incoming")
    }
}
