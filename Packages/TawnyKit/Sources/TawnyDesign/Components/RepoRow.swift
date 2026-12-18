import SwiftUI

/// What a repository row shows. Built by the feature layer from `RepoItem`.
public struct RepoRowModel: Sendable, Equatable {
    public enum Problem: Sendable, Equatable {
        /// The last operation failed; `title` names it ("Couldn't fetch from origin").
        case error(title: String)
        /// The folder is gone.
        case unavailable
    }

    public var name: String
    public var branch: String
    public var changes: Int
    public var ahead: Int
    public var behind: Int
    public var problem: Problem?
    /// `false` when the branch tracks no remote branch (never pushed, no remote, detached HEAD):
    /// there's nothing to be in sync with.
    public var hasUpstream: Bool
    /// Full path, for the tooltip.
    public var path: String?
    /// Pinned to the top of its tier: a pin beside the name.
    public var isPinned: Bool
    /// The remote the last fetch couldn't reach ("origin"), shown as a note after the branch.
    /// Not a problem: the local state is still right.
    public var unreachableRemote: String?
    /// The current branch's pull request (Phase 20). The row itself only marks failing checks, with
    /// a glyph when collapsed; expanded, the workspace shows the badge beside its tabs.
    public var openMRCount = 0
    public var pullRequest: PullRequestBadgeModel?

    public init(
        name: String,
        branch: String,
        changes: Int = 0,
        ahead: Int = 0,
        behind: Int = 0,
        problem: Problem? = nil,
        hasUpstream: Bool = true,
        path: String? = nil,
        isPinned: Bool = false,
        unreachableRemote: String? = nil,
        pullRequest: PullRequestBadgeModel? = nil
    ) {
        self.name = name
        self.branch = branch
        self.changes = changes
        self.ahead = ahead
        self.behind = behind
        self.problem = problem
        self.hasUpstream = hasUpstream
        self.path = path
        self.isPinned = isPinned
        self.unreachableRemote = unreachableRemote
        self.pullRequest = pullRequest
    }

    var isSynced: Bool {
        ahead == 0 && behind == 0
    }

    var isClean: Bool {
        problem == nil && changes == 0 && isSynced
    }

    /// The row's spoken summary, e.g. "track-api, branch main, 4 changed files, 2 commits to push".
    public var accessibilityLabel: String {
        // The branch is unknown until the first status, and for a missing folder.
        var parts = branch.isEmpty ? [name] : [name, String(localized: "branch \(String(describing: branch))")]
        switch problem {
        case let .error(title):
            parts.append(String(localized: "error: \(String(describing: title))"))
        case .unavailable:
            parts.append(String(localized: "folder not found"))
        case nil:
            parts.append(changes > 0 ? plural(changes, String(localized: "changed file")) : String(localized: "no local changes"))
            if ahead > 0 {
                parts.append(plural(ahead, "commit") + String(localized: " to push"))
            }
            if behind > 0 {
                parts.append(plural(behind, "commit") + String(localized: " to pull"))
            }
            // Unknown while the remote can't be reached: the note below says so instead.
            if isSynced, unreachableRemote == nil {
                parts.append(hasUpstream ? String(localized: "in sync with origin") : String(localized: "no upstream branch"))
            }
        }
        if let unreachableRemote {
            parts.append(String(localized: "\(String(describing: unreachableRemote)) not reachable"))
        }
        if openMRCount > 0 { parts.append("MR \(openMRCount)") }
        if let note = pullRequest?.rowNote {
            parts.append(note)
        }
        if isPinned {
            parts.append(String(localized: "pinned"))
        }
        return parts.joined(separator: ", ")
    }
}

func plural(_ count: Int, _ singular: String) -> String {
    if Bundle.main.preferredLocalizations.first?.hasPrefix("zh") == true {
        let label = NSLocalizedString(singular, comment: "Counted item")
        return "\(count) 个\(label)"
    }
    return "\(count) \(singular)\(count == 1 ? "" : "s")"
}

/// A repository summarised on two lines: status, name, branch, ahead/behind and local changes.
/// Clicking it expands the repository. The only button inside is Retry or Locate…; everything
/// else (Fetch, Pull, Push, Open in…, Remove) belongs in the context menu.
public struct RepoRow: View {
    let model: RepoRowModel
    let isExpanded: Bool
    /// When set, a spinner and this label ("Pulling…") replace the counts.
    let busyLabel: String?
    /// What the owl beside `busyLabel` acts out.
    let busyActivity: OwlActivity
    /// When set on an expanded row, the branch name becomes a button opening the branch switcher.
    let branchButtonTitle: String?
    let isDetachedBranch: Bool
    let isBranchSwitcherOpen: Bool
    let branchDisabledReason: String?
    let onBranch: (() -> Void)?
    let onToggle: () -> Void
    let onRetry: () -> Void
    let onLocate: () -> Void

    @Environment(\.tawnyForcedInteraction) private var forced
    @FocusState private var isFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered = false
    /// The owl finishes its act beside the new counts when Git was quicker.
    @State private var owl = OwlStage(.awake)
    /// A click focuses the row too, but the ring is for keyboard focus only (like `:focus-visible`).
    @State private var focusedByPointer = false

    public init(
        _ model: RepoRowModel,
        isExpanded: Bool = false,
        busyLabel: String? = nil,
        busyActivity: OwlActivity = .working,
        branchButtonTitle: String? = nil,
        isDetachedBranch: Bool = false,
        isBranchSwitcherOpen: Bool = false,
        branchDisabledReason: String? = nil,
        onBranch: (() -> Void)? = nil,
        onToggle: @escaping () -> Void = {},
        onRetry: @escaping () -> Void = {},
        onLocate: @escaping () -> Void = {}
    ) {
        self.model = model
        self.isExpanded = isExpanded
        self.busyLabel = busyLabel
        self.busyActivity = busyActivity
        self.branchButtonTitle = branchButtonTitle
        self.isDetachedBranch = isDetachedBranch
        self.isBranchSwitcherOpen = isBranchSwitcherOpen
        self.branchDisabledReason = branchDisabledReason
        self.onBranch = onBranch
        self.onToggle = onToggle
        self.onRetry = onRetry
        self.onLocate = onLocate
    }

    public var body: some View {
        HStack(spacing: 11) {
            tile
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: TawnySpace.s4) {
                    Text(model.name)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(nameIsQuiet ? TawnyColor.textSecondary : TawnyColor.textPrimary)
                        .lineLimit(1)
                    if model.isPinned {
                        // A shape, not only a colour, marks the pin; the spoken label says String(localized: "pinned").
                        Image(systemName: "pin.fill")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(TawnyColor.textSecondary)
                            .fixedSize()
                            .help(String(localized: "Pinned"))
                            .accessibilityHidden(true)
                    }
                    if !isExpanded, model.openMRCount > 0 {
                        StatusPill("MR \(model.openMRCount)", tone: .info).fixedSize()
                    }
                    if !isExpanded, let pullRequest = model.pullRequest, pullRequest.checksFailing {
                        PullRequestChecksGlyph(pullRequest)
                    }
                }
                meta
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: TawnySpace.s6) {
                if runningActivity != nil || (owl.activity != nil && model.problem == nil) {
                    owlView
                        .foregroundStyle(TawnyColor.textSecondary)
                }
                aside
            }
            .fixedSize()
            .onChange(of: runningActivity, initial: true) {
                guard !reduceMotion else { return }
                owl.show(.awake, activity: runningActivity, at: Date.timeIntervalSinceReferenceDate)
            }
            .advancing($owl)
        }
        .padding(.horizontal, TawnySpace.s10)
        .padding(.vertical, 9)
        .frame(minHeight: TawnySize.rowHeight)
        .background(background, in: RoundedRectangle(cornerRadius: TawnyRadius.lg, style: .continuous))
        .tawnyFocusRing((isFocused && !focusedByPointer) || forced == .focus, cornerRadius: TawnyRadius.lg, inset: 0)
        .contentShape(Rectangle())
        .onTapGesture {
            focusedByPointer = true
            onToggle()
        }
        .onChange(of: isFocused) { _, focused in
            if !focused {
                focusedByPointer = false
            }
        }
        .trackingHover($isHovered)
        .help(model.path ?? model.name)
        .accessibilityElement(children: hasBranchButton ? .contain : .ignore)
        // A container (expanded, with the branch button inside) loses its value, so the action in
        // progress ("Fetching…") goes into the label there.
        .accessibilityLabel(
            hasBranchButton ? [model.accessibilityLabel, busyLabel].compactMap(\.self)
                .joined(separator: ", ") : model.accessibilityLabel
        )
        .accessibilityValue(hasBranchButton ? "" : busyLabel ?? "")
        .accessibilityAddTraits(hasBranchButton ? [] : .isButton)
        .accessibilityHint(isExpanded ? String(localized: "Collapses the repository") : String(localized: "Expands the repository"))
        .accessibilityAction(.default, onToggle)
        .modifier(ProblemAction(problem: model.problem, isBusy: busyLabel != nil, onRetry: onRetry, onLocate: onLocate))
        // After the accessibility element is made, so the element VoiceOver reads is the one
        // that takes focus (and reports it): otherwise focus moves to a view it can't see.
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(.return) { onToggle(); return .handled }
        .onKeyPress(.space) { onToggle(); return .handled }
    }

    private var runningActivity: OwlActivity? {
        busyLabel == nil ? nil : busyActivity
    }

    @ViewBuilder private var owlView: some View {
        if owl.activity != nil {
            OwlStageView(stage: owl, height: 14)
                .accessibilityHidden(true)
        } else {
            TawnySpinner(busyActivity)
        }
    }

    private var hasBranchButton: Bool {
        isExpanded && onBranch != nil && !model.branch.isEmpty && model.problem != .unavailable
    }

    private var background: Color {
        // A failed repository is a tinted card, so it stands out from the list (expanded, it sits
        // on the raised card instead).
        if case .error = model.problem, !isExpanded {
            return TawnyColor.dangerFill
        }
        if isExpanded {
            return .clear
        }
        return isHovered || forced == .hover ? TawnyColor.fillHover : .clear
    }

    /// Clean and unavailable repositories are quieter (R11).
    private var nameIsQuiet: Bool {
        model.isClean || model.problem == .unavailable
    }

    /// The initial on its status colour: changes, commits to sync, in sync; or the problem's symbol.
    @ViewBuilder private var tile: some View {
        switch model.problem {
        case .error:
            StatusTile(systemImage: "exclamationmark.triangle.fill", tone: .danger)
        case .unavailable:
            StatusTile(systemImage: "folder.badge.questionmark", tone: .neutral)
        case nil:
            StatusTile(initialOf: model.name, tone: tone)
        }
    }

    private var tone: TawnyTone {
        if model.branch.isEmpty {
            return .neutral // still checking
        }
        if model.changes > 0 {
            return .warning
        }
        return model.isSynced ? .neutral : .info
    }

    private var meta: some View {
        Group {
            if hasBranchButton, let onBranch {
                HStack(spacing: TawnySpace.s4) {
                    BranchButton(
                        title: branchButtonTitle ?? model.branch,
                        isOpen: isBranchSwitcherOpen,
                        isDetached: isDetachedBranch,
                        disabledReason: branchDisabledReason,
                        onTap: onBranch
                    )
                    if let remote = model.unreachableRemote {
                        Label(String(localized: "\(String(describing: remote)) not reachable"), systemImage: "wifi.slash")
                            .labelStyle(.titleAndIcon)
                            .fixedSize()
                            .foregroundStyle(TawnyColor.textSecondary)
                            .help(String(localized: "The last fetch couldn’t reach \(String(describing: remote)). Check your connection or VPN."))
                    }
                }
            } else {
                switch model.problem {
                case let .error(title):
                    Text(title).foregroundStyle(TawnyColor.danger)
                case .unavailable:
                    Text(String(localized: "Folder not found")).foregroundStyle(TawnyColor.textSecondary)
                case nil where model.branch.isEmpty:
                    // Not read yet ("Checking…"): keep the line's height, without a bare branch icon.
                    Text(" ")
                case nil:
                    HStack(spacing: TawnySpace.s4) {
                        Text(model.branch)
                            .font(.system(size: 11, design: .monospaced))
                            .truncationMode(.tail)
                        if let remote = model.unreachableRemote {
                            // A symbol and words, not only a colour: the remote couldn't be reached.
                            Label(String(localized: "\(String(describing: remote)) not reachable"), systemImage: "wifi.slash")
                                .labelStyle(.titleAndIcon)
                                .fixedSize()
                                .help(String(localized: "The last fetch couldn’t reach \(String(describing: remote)). Check your connection or VPN."))
                        }
                    }
                    .foregroundStyle(TawnyColor.textSecondary)
                }
            }
        }
        .font(TawnyType.meta.font)
        .lineLimit(1)
    }

    @ViewBuilder private var aside: some View {
        if let busyLabel {
            Text(busyLabel)
                .font(TawnyType.meta.font)
                .foregroundStyle(TawnyColor.textSecondary)
        } else if case .error = model.problem {
            TawnyButton(String(localized: "Retry"), size: .small, action: onRetry)
        } else if model.problem == .unavailable {
            TawnyButton(String(localized: "Locate…"), size: .small, action: onLocate)
        } else if !model.branch.isEmpty {
            HStack(spacing: TawnySpace.s4) {
                if model.ahead > 0 {
                    StatusPill(String(model.ahead), systemImage: "arrow.up", tone: .info)
                }
                if model.behind > 0 {
                    StatusPill(String(model.behind), systemImage: "arrow.down", tone: .info)
                }
                if model.changes > 0 {
                    StatusPill(plural(model.changes, "file"), tone: .warning)
                } else if model.isSynced, !model.hasUpstream {
                    StatusPill(String(localized: "No upstream"), tone: .neutral)
                        .help(String(localized: "This branch doesn’t track a remote branch."))
                } else if model.isSynced, model.unreachableRemote == nil {
                    StatusPill(String(localized: "Synced"), systemImage: "checkmark", tone: .success)
                }
            }
        }
    }

    /// The Retry / Locate… button is inside a single accessibility element, so expose it as an action.
    private struct ProblemAction: ViewModifier {
        let problem: RepoRowModel.Problem?
        let isBusy: Bool
        let onRetry: () -> Void
        let onLocate: () -> Void

        func body(content: Content) -> some View {
            switch (problem, isBusy) {
            case (.error?, false): content.accessibilityAction(named: String(localized: "Retry"), onRetry)
            case (.unavailable?, false): content.accessibilityAction(named: String(localized: "Locate…"), onLocate)
            default: content
            }
        }
    }
}
