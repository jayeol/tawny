import SwiftUI
import TawnyCore
import TawnyDesign
import TawnyGit

/// Pull when there's something to pull, a menu for the rest, then Commit and Commit & Push (primary).
struct CommitActions: View {
    let model: PopoverModel
    let item: RepoItem

    /// Commit & Push needs a branch to push; a detached HEAD can only commit.
    static func canPush(_ item: RepoItem) -> Bool {
        item.snapshot.status?.branch.head != nil
    }

    var body: some View {
        let id = item.id
        let pending = model.pending[id]
        let blocker = model.commitBlocker(item)
        let busy = item.snapshot.busyAction?.progressLabel
        HStack(spacing: TawnySpace.s6) {
            SyncButtons(model: model, item: item, prominentOnly: true)
            RepoActionsMenu(model: model, item: item)
            Spacer(minLength: 0)
            if Self.canPush(item) {
                TawnyButton(String(localized: "Commit"), loadingTitle: pending == .action(.commit) ? String(localized: "Committing…") : nil, loadingActivity: .commit) {
                    model.commit(id, andPush: false)
                }
                .disabled(blocker != nil && pending != .action(.commit))
                .help(blocker?.hint ?? String(localized: "Commit the selected files (⌘↩)"))
                .accessibilityIdentifier("commit-button")
                TawnyButton(
                    String(localized: "Commit & Push"),
                    kind: .primary,
                    loadingTitle: pending == .commitAndPush ? busy ?? String(localized: "Committing…") : nil,
                    // Commits, then the push shows as the busy action.
                    loadingActivity: item.snapshot.busyAction == .push ? .push : .commit
                ) {
                    model.commit(id, andPush: true)
                }
                .disabled(blocker != nil && pending != .commitAndPush)
                .help(blocker?.hint ?? String(localized: "Commit the selected files, then push (⇧⌘↩)"))
                .accessibilityIdentifier("commit-push-button")
            } else {
                TawnyButton(
                    String(localized: "Commit"),
                    kind: .primary,
                    loadingTitle: pending == .action(.commit) ? String(localized: "Committing…") : nil,
                    loadingActivity: .commit
                ) {
                    model.commit(id, andPush: false)
                }
                .disabled(blocker != nil && pending != .action(.commit))
                .help(blocker?.hint ?? String(localized: "Commit the selected files (⌘↩)"))
                .accessibilityIdentifier("commit-button")
            }
        }
    }
}

/// Pull N and Push N buttons. In the Changes tab only Pull shows, and only when behind
/// (Commit & Push already pushes); with no local changes both show when they apply.
struct SyncButtons: View {
    let model: PopoverModel
    let item: RepoItem
    let prominentOnly: Bool

    var body: some View {
        let id = item.id
        let snapshot = item.snapshot
        let pending = model.pending[id]
        let enabled = model.canStart(item)
        if snapshot.behind > 0 {
            TawnyButton(
                String(localized: "Pull \(String(describing: snapshot.behind))"),
                systemImage: "arrow.down",
                loadingTitle: pending == .action(.pull) ? String(localized: "Pulling…") : nil,
                loadingActivity: .pull
            ) { model.pull(id) }
                .disabled(!enabled && pending != .action(.pull))
                .help(String(localized: "Pull \(String(describing: OverviewPresentation.countLabel(snapshot.behind, "commit"))) into your branch"))
                .accessibilityIdentifier("pull-button")
        }
        if !prominentOnly, snapshot.ahead > 0 {
            TawnyButton(
                String(localized: "Push \(String(describing: snapshot.ahead))"),
                systemImage: "arrow.up",
                kind: .primary,
                loadingTitle: pending == .action(.push) ? String(localized: "Pushing…") : nil,
                loadingActivity: .push
            ) { model.push(id) }
                .disabled(!enabled && pending != .action(.push))
                .accessibilityIdentifier("push-button")
        }
    }
}

/// Fetch, Pull and Push, so they stay in reach without crowding the commit actions (spec 6.5).
struct RepoActionsMenu: View {
    let model: PopoverModel
    let item: RepoItem

    var body: some View {
        let id = item.id
        let enabled = model.canStart(item)
        Menu {
            Button(String(localized: "Fetch"), systemImage: "arrow.clockwise") { model.fetch(id) }
                .disabled(!enabled)
            Button(item.snapshot.behind > 0 ? String(localized: "Pull \(String(describing: item.snapshot.behind))") : String(localized: "Pull"), systemImage: "arrow.down") {
                model.pull(id)
            }
            .disabled(!enabled || item.snapshot.behind == 0)
            Button(item.snapshot.ahead > 0 ? String(localized: "Push \(String(describing: item.snapshot.ahead))") : String(localized: "Push"), systemImage: "arrow.up") {
                model.push(id)
            }
            .disabled(!enabled || (item.snapshot.ahead == 0 && item.snapshot.status?.branch.canPublish != true))
            if let action = model.pullRequestMenuAction(id) {
                Divider()
                Button(action.title, systemImage: action.systemImage) { model.performPullRequestAction(id) }
            }
            if model.canUseSSH(id) {
                Button(String(localized: "Use SSH for Pushing and Pulling…"), systemImage: "key") { model.openSSHSetup(id) }
            }
            Divider()
            Button(String(localized: "Stash Changes…"), systemImage: "archivebox") {
                model.stashChanges(id)
            }
            .disabled(
                !enabled
                    || item.snapshot.changedFileCount == 0
                    || (item.snapshot.status?.operationInProgress != nil && item.snapshot.status?.operationInProgress != .bisect)
            )
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 13))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .frame(width: 24, height: TawnySize.controlHeight)
        .help(String(localized: "More actions"))
        .accessibilityLabel(String(localized: "More actions"))
        .accessibilityIdentifier("repo-actions-menu")
    }
}

/// A clean working tree: say so, and offer Push and Pull when they apply.
struct NoChanges: View {
    let model: PopoverModel
    let item: RepoItem
    let focus: FocusState<PopoverFocus?>.Binding

    var body: some View {
        let branch = item.snapshot.status?.branch
        VStack(alignment: .leading, spacing: TawnySpace.s8) {
            VStack(alignment: .leading, spacing: TawnySpace.s2) {
                Text(String(localized: "No local changes"))
                    .font(TawnyType.body.font.weight(.medium))
                    .foregroundStyle(TawnyColor.textPrimary)
                Text(branch?.upstream.map { String(localized: "Tracking \(String(describing: $0))") } ?? String(localized: "This branch doesn’t track a remote branch."))
                    .font(TawnyType.meta.font)
                    .foregroundStyle(TawnyColor.textSecondary)
            }
            if item.snapshot.behind > 0 {
                IncomingChangesSection(model: model, item: item, focus: focus)
            }
            StashesSection(model: model, item: item, focus: focus)
            HStack(spacing: TawnySpace.s6) {
                SyncButtons(model: model, item: item, prominentOnly: false)
                if let branch, branch.canPublish {
                    TawnyButton(
                        String(localized: "Publish Branch"),
                        systemImage: "arrow.up",
                        loadingTitle: model.pending[item.id] == .action(.push) ? String(localized: "Pushing…") : nil,
                        loadingActivity: .push
                    ) { model.push(item.id) }
                        .disabled(!model.canStart(item) && model.pending[item.id] != .action(.push))
                        .help(String(localized: "Push \(String(describing: branch.head ?? "this branch")) and track it on the remote"))
                        .accessibilityIdentifier("publish-button")
                }
                RepoActionsMenu(model: model, item: item)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The `"↓ N incoming"` disclosure section above Pull in Changes (Phase 13), folded by default.
struct IncomingChangesSection: View {
    let model: PopoverModel
    let item: RepoItem
    let focus: FocusState<PopoverFocus?>.Binding
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let id = item.id
        let isExpanded = model.isIncomingExpanded(id)
        let note = IncomingPresentation.pullNote(
            behavior: model.pullBehaviors[id],
            ahead: item.snapshot.ahead,
            behind: item.snapshot.behind,
            upstream: item.snapshot.status?.branch.upstream
        )
        VStack(alignment: .leading, spacing: 0) {
            IncomingDisclosureHeader(
                count: item.snapshot.behind,
                isExpanded: isExpanded,
                pullNote: note?.label,
                pullNoteIsWarning: note?.isWarning ?? false,
                tooltip: note?.tooltip,
                onToggle: { model.toggleIncomingExpanded(id) }
            )
            .focused(focus, equals: .incomingHeader(id))
            .id(PopoverFocus.incomingHeader(id))
            .accessibilityIdentifier("incoming-disclosure")
            if isExpanded {
                incomingList(id: id)
            }
        }
        .background(
            TawnyColor.infoFill.opacity(IncomingCommitRow.containerTintOpacity),
            in: RoundedRectangle(cornerRadius: TawnyRadius.sm)
        )
        .overlay(
            RoundedRectangle(cornerRadius: TawnyRadius.sm)
                .strokeBorder(TawnyColor.info.opacity(0.2), lineWidth: 0.5)
        )
        .animation(TawnyMotion.animation(TawnyMotion.expand, reduceMotion: reduceMotion), value: isExpanded)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("incoming-section")
    }

    @ViewBuilder
    private func incomingList(id: UUID) -> some View {
        switch model.incomings[id] {
        case nil, .loading:
            HStack(spacing: TawnySpace.s6) {
                ProgressView().controlSize(.small)
                Text(String(localized: "Loading incoming commits…"))
                    .font(TawnyType.meta.font)
                    .foregroundStyle(TawnyColor.textSecondary)
            }
            .padding(.horizontal, TawnySpace.s8)
            .padding(.vertical, TawnySpace.s6)
        case let .failed(error):
            InlineFeedback(
                .error,
                title: String(localized: "Couldn’t read incoming commits"),
                message: String(localized: "Git couldn’t list commits from the upstream branch."),
                details: error.technicalDetails
            ) {
                TawnyButton(String(localized: "Retry"), size: .small) {
                    Task { await model.loadIncoming(id) }
                }
            }
            .padding(TawnySpace.s6)
        case let .loaded(incoming):
            loadedList(id: id, incoming: incoming)
        }
    }

    private func loadedList(id: UUID, incoming: RepoIncoming) -> some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            VStack(alignment: .leading, spacing: 0) {
                ForEach(incoming.commits) { commit in
                    IncomingCommitRow(
                        IncomingPresentation.rowModel(commit, now: context.date),
                        isSelected: model.isCommitOpen(id, commit.hash),
                        showsTag: false,
                        onSelect: { model.toggleCommit(id, commit.hash) },
                        onCopyHash: { model.copyCommitHash(commit) }
                    )
                    .focused(focus, equals: .incomingCommit(id, commit.hash))
                    .id(PopoverFocus.incomingCommit(id, commit.hash))
                    .accessibilityIdentifier("incoming-commit-row-\(commit.shortHash)")
                }
                if incoming.totalCount > incoming.commits.count {
                    Text(String(localized: "and \(String(describing: incoming.totalCount - incoming.commits.count)) more"))
                        .font(TawnyType.meta.font)
                        .foregroundStyle(TawnyColor.textSecondary)
                        .padding(.horizontal, TawnySpace.s6)
                        .padding(.vertical, TawnySpace.s4)
                }
            }
            .padding(.horizontal, TawnySpace.s4)
            .padding(.bottom, TawnySpace.s4)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("incoming-commit-list")
    }
}

extension BranchStatus {
    /// A branch with commits that tracks nothing yet can be pushed, which sets its upstream.
    var canPublish: Bool {
        head != nil && commit != nil && upstream == nil
    }
}

/// A failed push, pull, commit, discard or fetch, with Retry (spec 10.3).
struct FailureFeedback: View {
    let model: PopoverModel
    let item: RepoItem
    let problem: RepoProblem

    var body: some View {
        let copy = OverviewPresentation.errorCopy(problem, item: item)
        let details: String? = if case let .failed(_, error) = problem {
            error.technicalDetails
        } else {
            nil
        }
        InlineFeedback(.error, title: copy?.title, message: copy?.message, details: details) {
            if Self.needsSSHSetup(problem), model.pullRequests != nil {
                // The recovery first: the host's account in Settings, where the key and host key are.
                TawnyButton(String(localized: "Set Up SSH…"), size: .small) { model.openSSHSetup(item.id) }
                    .accessibilityIdentifier("set-up-ssh")
                TawnyButton(String(localized: "Retry"), kind: .plain, size: .small) { model.retry(item.id) }
                    .disabled(!model.canStart(item))
            } else {
                TawnyButton(String(localized: "Retry"), size: .small) { model.retry(item.id) }
                    .disabled(!model.canStart(item))
                // Tawny doesn't resolve conflicts (spec 6.5): it hands them to the editor.
                let app = Self.recoveryApp(problem, editor: model.editor(for: item.id))
                TawnyButton(String(localized: "Open in \(String(describing: app.name))"), systemImage: app.systemImage, kind: .plain, size: .small) {
                    model.open(item.id, in: app)
                }
            }
        }
        .accessibilityIdentifier("action-error")
    }

    /// The server refused the SSH key, or its host key isn't trusted yet.
    static func needsSSHSetup(_ problem: RepoProblem) -> Bool {
        if case let .failed(_, error) = problem {
            return PopoverModel.isSSHProblem(error)
        }
        return false
    }

    static func recoveryApp(_ problem: RepoProblem, editor: ExternalApp?) -> ExternalApp {
        if case let .failed(_, error) = problem, case .mergeConflict = error.kind, let editor {
            return editor
        }
        return .terminal
    }
}

/// "Open in: VS Code · Terminal · Finder" (spec 6.6). With no editor installed, the slot stays,
/// disabled, saying what to install.
struct OpenInBar: View {
    let model: PopoverModel
    let item: RepoItem

    var body: some View {
        let id = item.id
        HStack(spacing: TawnySpace.s2) {
            Text(String(localized: "Open in"))
                .font(TawnyType.meta.font)
                .foregroundStyle(TawnyColor.textSecondary)
            if let editor = model.editor(for: id) {
                TawnyButton(editor.name, kind: .plain, size: .small) { model.open(id, in: editor) }
            } else {
                TawnyButton(String(localized: "Editor"), kind: .plain, size: .small) {}
                    .disabled(true)
                    .help(String(localized: "Install VS Code, Cursor, Zed, Sublime Text or Xcode to open repositories from Tawny."))
            }
            dot
            TawnyButton(ExternalApp.terminal.name, kind: .plain, size: .small) { model.open(id, in: .terminal) }
            dot
            TawnyButton("Finder", kind: .plain, size: .small) { model.reveal(id) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Open in"))
    }

    private var dot: some View {
        Text("·")
            .font(TawnyType.meta.font)
            .foregroundStyle(TawnyColor.textTertiary)
            .accessibilityHidden(true)
    }
}
