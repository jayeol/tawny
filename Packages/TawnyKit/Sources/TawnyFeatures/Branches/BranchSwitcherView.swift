import SwiftUI
import TawnyCore
import TawnyDesign
import TawnyGit

/// Searchable branch list and New Branch… form inside the expanded repository card (Phase 14).
struct BranchSwitcherView: View {
    @Bindable var model: PopoverModel
    let item: RepoItem
    let focus: FocusState<PopoverFocus?>.Binding

    @State private var listHeight: CGFloat = 0

    private static let maxListHeight: CGFloat = 240

    var body: some View {
        let id = item.id
        VStack(alignment: .leading, spacing: TawnySpace.s8) {
            if model.isCreatingBranch {
                newBranchForm(id: id)
            } else {
                branchListContent(id: id)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, TawnySpace.s4)
        .padding(.horizontal, Workspace.inset)
        .padding(.bottom, TawnySpace.s10)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("branch-switcher")
    }

    // MARK: - Searchable branch list

    @ViewBuilder
    private func branchListContent(id: UUID) -> some View {
        branchSearchField(id: id)
        switch model.branchesByRepo[id] {
        case nil, .loading:
            HStack(spacing: TawnySpace.s6) {
                ProgressView().controlSize(.small)
                Text(String(localized: "Loading branches…"))
                    .font(TawnyType.meta.font)
                    .foregroundStyle(TawnyColor.textSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
        case let .failed(error):
            InlineFeedback(
                .error,
                title: String(localized: "Couldn’t list branches"),
                message: ErrorCopy.message(error, action: nil),
                details: error.technicalDetails
            ) {
                TawnyButton(String(localized: "Retry"), size: .small) {
                    Task { await model.loadBranches(id) }
                }
            }
        case let .loaded(allBranches):
            let filtered = BranchSwitcherModel.filter(allBranches, query: model.branchSearchText)
            if filtered.isEmpty {
                emptyBranches(id: id, hadAny: !allBranches.isEmpty)
            } else {
                branchScrollList(id: id, branches: filtered)
            }
        }
        Rectangle()
            .fill(TawnyColor.separator)
            .frame(height: 0.5)
        NewBranchTrigger(isFocused: focus.wrappedValue == .newBranch(id)) {
            model.openNewBranchForm(id)
        }
        .focused(focus, equals: .newBranch(id))
        .id(PopoverFocus.newBranch(id))
        .accessibilityIdentifier("new-branch-button")
    }

    private func branchSearchField(id: UUID) -> some View {
        let isFocused = focus.wrappedValue == .branchSearch(id)
        return HStack(spacing: TawnySpace.s6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(TawnyColor.textSecondary)
                .accessibilityHidden(true)
            TextField(
                String(localized: "Filter branches"),
                text: $model.branchSearchText,
                prompt: Text(String(localized: "Filter branches…")).foregroundStyle(TawnyColor.textTertiary)
            )
            .textFieldStyle(.plain)
            .font(TawnyType.input.font)
            .foregroundStyle(TawnyColor.textPrimary)
            .focused(focus, equals: .branchSearch(id))
            .accessibilityLabel(String(localized: "Filter branches"))
            .accessibilityIdentifier("branch-search-field")
            .onKeyPress(.downArrow) {
                model.moveFocus(by: 1)
                return .handled
            }
            .onKeyPress(.upArrow) {
                model.moveFocus(by: -1)
                return .handled
            }
            if !model.branchSearchText.isEmpty {
                clearSearchButton(id: id)
            }
        }
        .padding(.horizontal, TawnySpace.s8)
        .frame(height: TawnySize.controlHeight)
        .background(TawnyColor.background.opacity(0.7), in: RoundedRectangle(cornerRadius: TawnyRadius.sm, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: TawnyRadius.sm, style: .continuous)
                .strokeBorder(isFocused ? Color.clear : TawnyColor.controlBorder, lineWidth: 0.5)
        }
        .tawnyFocusRing(isFocused, cornerRadius: TawnyRadius.sm, inset: 0)
        .onAppear { focusBranchSearch(id) }
        .onChange(of: model.branchSearchFocusRequests) { focusBranchSearch(id) }
    }

    private func clearSearchButton(id: UUID) -> some View {
        Button {
            model.branchSearchText = ""
            focus.wrappedValue = .branchSearch(id)
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 7, weight: .bold))
                .foregroundStyle(TawnyColor.surface)
                .frame(width: 14, height: 14)
                .background(TawnyColor.textTertiary, in: Circle())
                .frame(width: 16, height: 16)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .help(String(localized: "Clear branch search"))
        .accessibilityLabel(String(localized: "Clear branch search"))
    }

    private func branchScrollList(id: UUID, branches: [Branch]) -> some View {
        let local = branches.filter { !$0.isRemote }
        let remote = branches.filter(\.isRemote)
        let now = Date()
        return ScrollViewReader { proxy in
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(local) { branch in
                        branchItemRow(id: id, branch: branch, now: now)
                    }
                    if !remote.isEmpty {
                        Text(String(localized: "Remote"))
                            .font(TawnyType.section.font)
                            .foregroundStyle(TawnyColor.textSecondary)
                            .padding(.horizontal, TawnySpace.s8)
                            .padding(.top, local.isEmpty ? 0 : TawnySpace.s6)
                            .padding(.bottom, TawnySpace.s2)
                            .accessibilityAddTraits(.isHeader)
                        ForEach(remote) { branch in
                            branchItemRow(id: id, branch: branch, now: now)
                        }
                    }
                }
                .onGeometryChange(for: CGFloat.self, of: \.size.height) { listHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(listHeight, Self.maxListHeight))
            .onChange(of: focus.wrappedValue) { _, newValue in
                if case let .branch(repoID, branchID) = newValue, repoID == id {
                    proxy.scrollTo(PopoverFocus.branch(repoID, branchID))
                }
            }
        }
    }

    private func branchItemRow(id: UUID, branch: Branch, now: Date) -> some View {
        let current = item.snapshot.status?.branch.head
        let canMerge = !branch.isCurrent && item.snapshot.status?.operationInProgress == nil
        return BranchRow(
            BranchSwitcherModel.rowModel(branch, now: now),
            merge: canMerge ? (MergePresentation.menuTitle(branch.name, into: current), { model.openMerge(id, branch: branch) }) :
                nil
        ) {
            model.switchBranch(id, to: branch)
        }
        .focused(focus, equals: .branch(id, branch.id))
        .id(PopoverFocus.branch(id, branch.id))
        .accessibilityIdentifier("branch-row-\(branch.name)")
    }

    @ViewBuilder
    private func emptyBranches(id: UUID, hadAny: Bool) -> some View {
        if hadAny {
            VStack(spacing: TawnySpace.s6) {
                Text(String(localized: "No branches match “\(String(describing: model.branchSearchText))”"))
                    .font(TawnyType.meta.font)
                    .foregroundStyle(TawnyColor.textSecondary)
                TawnyButton(String(localized: "Clear Search"), size: .small) {
                    model.branchSearchText = ""
                    focus.wrappedValue = .branchSearch(id)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 56)
        } else {
            Text(String(localized: "No commits yet. Create a branch below to start one on your first commit."))
                .font(TawnyType.meta.font)
                .foregroundStyle(TawnyColor.textSecondary)
                .padding(.vertical, TawnySpace.s6)
        }
    }

    // MARK: - New branch form

    private func newBranchForm(id: UUID) -> some View {
        let source = OverviewPresentation.expandedBranchLabel(item.snapshot.status)
        let trimmed = model.newBranchName.trimmingCharacters(in: .whitespacesAndNewlines)
        let loading = model.pending[id] == .action(.createBranch) ? String(localized: "Creating branch…") : nil
        return VStack(alignment: .leading, spacing: TawnySpace.s8) {
            Text(String(localized: "New branch from \(String(describing: source))"))
                .font(TawnyType.meta.font.weight(.medium))
                .foregroundStyle(TawnyColor.textSecondary)
                .lineLimit(1)
            newBranchField(id: id)
            if let error = model.createBranchError {
                InlineFeedback(
                    .error,
                    title: ErrorCopy.title(error, action: .createBranch, remote: nil),
                    message: ErrorCopy.message(error, action: .createBranch),
                    details: error.technicalDetails
                )
                .accessibilityIdentifier("new-branch-error")
            }
            HStack(spacing: TawnySpace.s6) {
                TawnyButton(String(localized: "Cancel"), kind: .secondary) { model.cancelNewBranch() }
                    .accessibilityIdentifier("cancel-new-branch-button")
                Spacer(minLength: 0)
                TawnyButton(String(localized: "Create Branch"), kind: .primary, loadingTitle: loading, loadingActivity: .switchBranch) {
                    model.createBranch(id)
                }
                .disabled(trimmed.isEmpty || (!model.canStart(item) && loading == nil))
                .accessibilityIdentifier("create-branch-button")
            }
        }
    }

    private func newBranchField(id: UUID) -> some View {
        let isFocused = focus.wrappedValue == .newBranchName(id)
        return TextField(
            String(localized: "Branch name"),
            text: $model.newBranchName,
            prompt: Text(String(localized: "Branch name…")).foregroundStyle(TawnyColor.textTertiary)
        )
        .textFieldStyle(.plain)
        .font(TawnyType.mono.font)
        .foregroundStyle(TawnyColor.textPrimary)
        .focused(focus, equals: .newBranchName(id))
        .accessibilityLabel(String(localized: "Branch name"))
        .accessibilityIdentifier("new-branch-field")
        .onSubmit { model.createBranch(id) }
        .padding(.horizontal, TawnySpace.s8)
        .frame(height: TawnySize.controlHeight)
        .background(TawnyColor.background.opacity(0.7), in: RoundedRectangle(cornerRadius: TawnyRadius.sm, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: TawnyRadius.sm, style: .continuous)
                .strokeBorder(isFocused ? Color.clear : TawnyColor.controlBorder, lineWidth: 0.5)
        }
        .tawnyFocusRing(isFocused, cornerRadius: TawnyRadius.sm, inset: 0)
        .onAppear { focusNewBranchField(id) }
        .onChange(of: model.newBranchFocusRequests) { focusNewBranchField(id) }
    }

    private func focusBranchSearch(_ id: UUID) {
        Task { @MainActor in focus.wrappedValue = .branchSearch(id) }
    }

    private func focusNewBranchField(_ id: UUID) {
        Task { @MainActor in focus.wrappedValue = .newBranchName(id) }
    }
}

/// The "New Branch…" action at the bottom of the branch list, reachable by both pointer and ↑/↓.
private struct NewBranchTrigger: View {
    let isFocused: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        HStack(spacing: TawnySpace.s6) {
            Image(systemName: "plus")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(TawnyColor.accentText)
                .frame(width: 14)
                .accessibilityHidden(true)
            Text(String(localized: "New Branch…"))
                .font(TawnyType.button.font)
                .foregroundStyle(TawnyColor.textPrimary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, TawnySpace.s8)
        .frame(height: TawnySize.fileRowHeight)
        .background(
            isHovered ? TawnyColor.fillHover : .clear,
            in: RoundedRectangle(cornerRadius: TawnyRadius.sm, style: .continuous)
        )
        .tawnyFocusRing(isFocused, cornerRadius: TawnyRadius.sm, inset: 0)
        .contentShape(Rectangle())
        .onTapGesture(perform: action)
        .trackingHover($isHovered)
        .help(String(localized: "Create a new branch from here"))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "New Branch…"))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(.default, action)
        .focusable()
        .focusEffectDisabled()
        .onKeyPress(.return) { action(); return .handled }
        .onKeyPress(.space) { action(); return .handled }
    }
}

/// Inline error when switching branches fails: names the target branch and lets you dismiss
/// without turning the repository row itself into a broken/error state.
struct SwitchFailureBanner: View {
    let model: PopoverModel
    let item: RepoItem
    let failure: SwitchFailure

    private var canRetryDirectly: Bool {
        if case .localChangesWouldBeOverwritten = failure.error.kind {
            return false
        }
        return true
    }

    var body: some View {
        InlineFeedback(
            .error,
            title: String(localized: "Couldn’t switch to \(String(describing: failure.target.name))"),
            message: ErrorCopy.message(failure.error, action: .switchBranch),
            details: failure.error.technicalDetails
        ) {
            if canRetryDirectly {
                TawnyButton(String(localized: "Retry"), size: .small) { model.switchBranch(item.id, to: failure.target) }
                    .disabled(!model.canStart(item))
            } else {
                TawnyButton(String(localized: "Open in Terminal"), systemImage: "terminal", kind: .plain, size: .small) {
                    model.open(item.id, in: .terminal)
                }
            }
            TawnyButton(String(localized: "Dismiss"), kind: .plain, size: .small) {
                model.dismissSwitchError(item.id)
            }
            .accessibilityIdentifier("dismiss-switch-error")
        }
        .accessibilityIdentifier("switch-error")
    }
}
