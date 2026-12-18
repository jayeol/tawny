import SwiftUI
import TawnyCore
import TawnyDesign
import TawnyGit

/// The list area: rows (with the expanded repository), or the right empty state.
struct OverviewList: View {
    @Bindable var model: PopoverModel
    let focus: FocusState<PopoverFocus?>.Binding

    var body: some View {
        // A new filter brings in a new page: from the right when it's further along the bar, from
        // the left when it's back towards All.
        content
            .modifier(PageIn(from: model.filterMovedForward ? .trailing : .leading, animated: model.hasSwitchedFilter))
            // Inside the identity, so each filter's page starts hidden and comes in.
            .id(model.filter)
    }

    @ViewBuilder private var content: some View {
        if model.store == nil {
            GitMissingState()
        } else if !model.hasRepositories {
            EmptyState(
                symbol: nil,
                title: String(localized: "No repositories yet"),
                message: String(localized: "Add a repository or scan a folder to get started.")
            ) {
                TawnyButton(String(localized: "Scan Folder…"), action: model.scanFolder)
                TawnyButton(String(localized: "Add Repository…"), systemImage: "plus", kind: .primary, action: model.addRepository)
            }
        } else if model.showsMergeRequests {
            MergeRequestList(model: model)
        } else if model.visibleItems.isEmpty {
            noMatches
        } else {
            // No spacing of its own: each item adds `itemSpacing` below itself, so the expanded
            // repository's file rows can sit flush.
            LazyVStack(spacing: 0) {
                if model.allClean, model.filter == .all, model.searchText.isEmpty {
                    InlineFeedback(.success, message: String(localized: "All repositories are up to date."), compact: true)
                        .padding(.top, TawnySpace.s2)
                        .padding(.bottom, TawnySpace.s6 + itemSpacing)
                }
                ForEach(model.visibleSections) { section in
                    OverviewSection(model: model, section: section, focus: focus)
                }
            }
            .backgroundPreferenceValue(CardPiecesKey.self) { ExpandedCard(pieces: $0) }
            .padding(.top, TawnySpace.s4)
            .padding(.bottom, TawnySpace.s10 - itemSpacing)
            .padding(.horizontal, TawnySpace.s10)
        }
    }

    @ViewBuilder private var noMatches: some View {
        if !model.searchText.isEmpty {
            let within = model.filter == .all ? "." : " within \(model.filter.title)."
            EmptyState(
                symbol: "magnifyingglass",
                title: String(localized: "No repositories match “\(String(describing: model.searchText))”"),
                message: String(localized: "Search checks repository and branch names\(String(describing: within))")
            ) {
                TawnyButton(String(localized: "Clear Search")) {
                    model.searchText = ""
                    focus.wrappedValue = .search
                }
            }
        } else {
            let (title, message) = switch model.filter {
            case .changed: (String(localized: "No uncommitted changes"), String(localized: "Every working tree is clean."))
            case .needsPush: (String(localized: "Nothing to push"), String(localized: "No local commits are waiting for a remote."))
            case .needsPull: (String(localized: "Nothing to pull"), String(localized: "You’re up to date with every remote."))
            case .all: (String(localized: "No repositories"), "")
            }
            EmptyState(symbol: "checkmark.circle", symbolColor: TawnyColor.success, title: title, message: message) {
                TawnyButton(String(localized: "Show All")) { model.filter = .all }
            }
        }
    }
}

/// The space below each item of the list.
private let itemSpacing = TawnySpace.s4

/// Scroll target for a group's header.
struct GroupAnchor: Hashable {
    let id: UUID
}

/// A group's header and, unless it's collapsed, its rows. Without groups, just the rows.
private struct OverviewSection: View {
    let model: PopoverModel
    let section: RepoSection
    let focus: FocusState<PopoverFocus?>.Binding

    var body: some View {
        let isCollapsed = model.isCollapsed(section)
        if let group = section.group, let header = model.headerModel(for: section) {
            GroupHeader(header, isCollapsed: isCollapsed) { model.toggleGroup(group.id) }
                .focused(focus, equals: .group(group.id))
                .accessibilityIdentifier("group-header-\(group.name)")
                .id(GroupAnchor(id: group.id))
                // Space above every header but the first, so groups read as blocks.
                .padding(.top, model.visibleSections.first?.id == section.id ? 0 : TawnySpace.s6)
                .padding(.bottom, itemSpacing)
        } else if !model.groups.isEmpty {
            // Ungrouped rows get a plain heading, or they'd read as part of the group above.
            HStack(spacing: TawnySpace.s4) {
                Text(String(localized: "Other"))
                    .tawnyText(TawnyType.section)
                    .foregroundStyle(TawnyColor.textSecondary)
                Text("\(section.items.count)")
                    .tawnyText(TawnyType.meta)
                    .foregroundStyle(TawnyColor.textTertiary)
                Spacer(minLength: 0)
            }
            // Lines up with the group names, after their chevrons.
            .padding(.leading, TawnySpace.s6 + 10 + TawnySpace.s4)
            .frame(height: 24)
            .padding(.top, model.visibleSections.first?.id == section.id ? 0 : TawnySpace.s6)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityIdentifier("group-header-other")
            .padding(.bottom, itemSpacing)
        }
        if !isCollapsed {
            ForEach(section.items) { item in
                OverviewRow(model: model, item: item, focus: focus)
            }
        }
    }
}

/// One repository: its row, its context menu and, when expanded, its well.
///
/// Expanded on a list of files, it's several items of the lazy list (see `Workspace`): the row with
/// the tabs, one per file, then the rest. Each reports its frame so the list can draw one raised card
/// behind them all.
private struct OverviewRow: View {
    let model: PopoverModel
    let item: RepoItem
    let focus: FocusState<PopoverFocus?>.Binding
    /// Set once a tab is chosen, so the first tab doesn't slide in as the repository expands.
    @State private var hasSwitchedTab = false

    var body: some View {
        let isExpanded = model.expandedID == item.id
        // Stays open while an action runs from inside it; only a still-checking row has nothing to show.
        let showsWell = isExpanded && !item.snapshot.isChecking
        let problem = model.problem(for: item)
        let showsWorkspace = showsWell && !ExpandedWell.replacesWorkspace(problem)
        let showsSwitcher = showsWorkspace && model.isBranchSwitcherOpen(item.id)
        let mergeSheet = showsWorkspace ? model.mergeSheet.flatMap { $0.repositoryID == item.id ? $0 : nil } : nil
        let showsWorkspaceItems = showsWorkspace && !showsSwitcher && mergeSheet == nil
        let busy = OverviewPresentation.busyLabel(item.snapshot)
        let branchStatus = item.snapshot.status
        VStack(spacing: 0) {
            RepoRow(
                model.rowModel(for: item),
                isExpanded: isExpanded,
                busyLabel: busy,
                busyActivity: OverviewPresentation.busyActivity(item.snapshot),
                branchButtonTitle: OverviewPresentation.expandedBranchLabel(branchStatus),
                isDetachedBranch: branchStatus?.branch.isDetached ?? false,
                isBranchSwitcherOpen: showsSwitcher,
                branchDisabledReason: OverviewPresentation.branchDisabledReason(branchStatus),
                onBranch: showsWorkspace ? { model.toggleBranchSwitcher(item.id) } : nil,
                onToggle: { model.toggleExpanded(item.id) },
                onRetry: { model.retry(item.id) },
                onLocate: { model.locate(item.id) }
            )
            .focused(focus, equals: .row(item.id))
            .contextMenu { RepoContextMenu(model: model, item: item) }
            .modifier(RowActions(model: model, item: item))
            .accessibilityIdentifier("repo-row-\(item.repository.displayName)")
            if showsSwitcher {
                BranchSwitcherView(model: model, item: item, focus: focus)
                    .transition(.opacity)
            } else if let mergeSheet {
                PopoverMergeSheet(model: model, sheet: mergeSheet, id: item.id, focus: focus)
                    .transition(.opacity)
            } else if showsWorkspace {
                WorkspaceHead(model: model, item: item, failure: problem, focus: focus, hasSwitched: $hasSwitchedTab)
                    .transition(.opacity)
            } else if showsWell {
                ExpandedWell(model: model, item: item, problem: problem)
                    .transition(.opacity)
            }
        }
        .cardPiece(isExpanded, top: true, bottom: !showsWorkspaceItems)
        .padding(.top, isExpanded ? TawnySpace.s2 : 0)
        .padding(.bottom, showsWorkspaceItems ? 0 : (isExpanded ? TawnySpace.s2 : 0) + itemSpacing)
        .id(item.id)
        if showsWorkspaceItems {
            ForEach(Workspace.files(model, item)) { change in
                WorkspaceFile(model: model, id: item.id, change: change, focus: focus)
                    .cardPiece(true, top: false, bottom: false)
                    .transition(.opacity)
            }
            WorkspaceTail(model: model, item: item, failure: problem, focus: focus, hasSwitched: $hasSwitchedTab)
                .cardPiece(true, top: false, bottom: true)
                .padding(.bottom, TawnySpace.s2 + itemSpacing)
                .transition(.opacity)
        }
    }
}

/// Fetch, Pull and Push for VoiceOver, which can't open the context menu from a single element.
private struct RowActions: ViewModifier {
    let model: PopoverModel
    let item: RepoItem

    func body(content: Content) -> some View {
        let menu = RepoMenuState(item: item, problem: model.problem(for: item))
        content
            .accessibilityAction(named: String(localized: "Fetch")) {
                if menu.canFetch {
                    model.fetch(item.id)
                }
            }
            .accessibilityAction(named: String(localized: "Pull")) {
                if menu.canPull {
                    model.pull(item.id)
                }
            }
            .accessibilityAction(named: String(localized: "Push")) {
                if menu.canPush {
                    model.push(item.id)
                }
            }
            .accessibilityAction(named: item.repository.isPinned ? String(localized: "Unpin") : String(localized: "Pin to Top")) {
                model.setPinned(item.id, !item.repository.isPinned)
            }
    }
}

/// Which row menu items apply.
struct RepoMenuState {
    let item: RepoItem
    let problem: RepoProblem?

    private var isBlocked: Bool {
        item.snapshot.busyAction != nil || item.snapshot.isChecking || item.snapshot.refreshError != nil
    }

    var canFetch: Bool {
        !isBlocked
    }

    var canPull: Bool {
        !isBlocked && item.snapshot.behind > 0
    }

    /// Something to push, or a branch to publish.
    var canPush: Bool {
        !isBlocked && (item.snapshot.ahead > 0 || item.snapshot.status?.branch.canPublish == true)
    }

    var isUnavailable: Bool {
        problem == .unavailable
    }
}

/// Right-click a row (spec 8.2): Git actions, then Open in…, then Remove from Tawny….
private struct RepoContextMenu: View {
    let model: PopoverModel
    let item: RepoItem

    var body: some View {
        let menu = RepoMenuState(item: item, problem: model.problem(for: item))
        let id = item.id
        Button(String(localized: "Fetch"), systemImage: "arrow.clockwise") { model.fetch(id) }
            .disabled(!menu.canFetch)
        Button(item.snapshot.behind > 0 ? String(localized: "Pull \(String(describing: item.snapshot.behind))") : String(localized: "Pull"), systemImage: "arrow.down") { model.pull(id) }
            .disabled(!menu.canPull)
        Button(item.snapshot.ahead > 0 ? String(localized: "Push \(String(describing: item.snapshot.ahead))") : String(localized: "Push"), systemImage: "arrow.up") { model.push(id) }
            .disabled(!menu.canPush)
        Divider()
        Button(String(localized: "Open Full Graph"), systemImage: "point.3.filled.connected.trianglepath.dotted") {
            model.openGraph(id)
        }
        .disabled(menu.isUnavailable)
        if let action = model.pullRequestMenuAction(id) {
            Button(action.title, systemImage: action.systemImage) { model.performPullRequestAction(id) }
        }
        if model.canUseSSH(id) {
            Button(String(localized: "Use SSH for Pushing and Pulling…"), systemImage: "key") { model.openSSHSetup(id) }
        }
        Divider()
        ForEach(model.launcher.openInApps(preferring: model.store?.editorID(for: item.id))) { app in
            Button(String(localized: "Open in \(String(describing: app.name))"), systemImage: app.systemImage) { model.open(id, in: app) }
                .disabled(menu.isUnavailable)
        }
        Button(String(localized: "Reveal in Finder"), systemImage: "folder") { model.reveal(id) }
            .disabled(menu.isUnavailable)
        Button(String(localized: "Copy Path"), systemImage: "doc.on.doc") { model.copyPath(id) }
        Divider()
        PinButton(model: model, item: item)
        MoveToGroupMenu(model: model, item: item)
        Button(String(localized: "Remove from Tawny…"), systemImage: "trash", role: .destructive) { model.remove(id) }
    }
}

/// Pin to Top / Unpin, in the row's context menu and in Settings → Repositories.
struct PinButton: View {
    let model: PopoverModel
    let item: RepoItem

    var body: some View {
        let isPinned = item.repository.isPinned
        Button(isPinned ? String(localized: "Unpin") : String(localized: "Pin to Top"), systemImage: isPinned ? "pin.slash" : "pin") {
            model.setPinned(item.id, !isPinned)
        }
    }
}

/// Move to Group ▸ in the row's menu, once there are groups.
struct MoveToGroupMenu: View {
    let model: PopoverModel
    let item: RepoItem

    var body: some View {
        if !model.groups.isEmpty {
            let current = item.repository.groupID
            Menu(String(localized: "Move to Group"), systemImage: "folder") {
                ForEach(model.groups) { group in
                    Toggle(group.name, isOn: Binding(
                        get: { current == group.id },
                        set: {
                            if $0 {
                                model.move(item.id, toGroup: group.id)
                            }
                        }
                    ))
                }
                Divider()
                Button(String(localized: "Remove from Group")) { model.move(item.id, toGroup: nil) }
                    .disabled(current == nil)
            }
        }
    }
}

/// A calm, centred empty state: glyph, title, one line of help, and its actions.
struct EmptyState<Actions: View>: View {
    var symbol: String?
    var symbolColor: Color = TawnyColor.textSecondary
    let title: String
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: TawnySpace.s6) {
            Group {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: 26, weight: .light))
                        .foregroundStyle(symbolColor)
                } else {
                    OwlIcon(.asleep, height: 40)
                        .foregroundStyle(TawnyColor.textSecondary)
                }
            }
            .padding(.bottom, TawnySpace.s4)
            .accessibilityHidden(true)
            Text(title)
                .tawnyText(TawnyType.emptyTitle)
                .foregroundStyle(TawnyColor.textPrimary)
                .multilineTextAlignment(.center)
            if !message.isEmpty {
                Text(message)
                    .font(.system(size: 12))
                    .lineSpacing(2)
                    .foregroundStyle(TawnyColor.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 260)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: TawnySpace.s8) { actions }
                .padding(.top, TawnySpace.s10)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, TawnySpace.s24)
        .padding(.horizontal, TawnySpace.s16)
        .padding(.bottom, 28)
    }
}

/// No Git executable: nothing else can work, so say how to fix it.
private struct GitMissingState: View {
    var body: some View {
        InlineFeedback(
            .error,
            title: String(localized: "Git isn’t available"),
            message: String(localized: "Tawny needs Git to read your repositories. Install the Command Line Tools with ")
                + String(localized: "`xcode-select --install`, then reopen Tawny.")
        )
        .padding(TawnySpace.s14)
    }
}
