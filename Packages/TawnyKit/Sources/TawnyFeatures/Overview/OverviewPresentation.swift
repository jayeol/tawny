import Foundation
import TawnyCore
import TawnyDesign
import TawnyGit

/// A push or pull that failed from the row's context menu. Fetch failures live in the store
/// (`RepoSnapshot.fetchError`), because auto-fetch reports them too.
public struct ActionFailure: Equatable, Sendable {
    public var action: RepoAction
    public var error: GitError
    /// A failed commit that was meant to be pushed too: Retry does both.
    public var thenPush: Bool

    public init(action: RepoAction, error: GitError, thenPush: Bool = false) {
        self.action = action
        self.error = error
        self.thenPush = thenPush
    }
}

/// What's wrong with a repository, in the order the row shows it.
public enum RepoProblem: Equatable, Sendable {
    case unavailable
    case failed(action: RepoAction?, error: GitError)
}

/// Turns store state into what the Overview shows. Pure, so the rules are testable without views.
public enum OverviewPresentation {
    /// The remote a branch tracks: "origin" for "origin/main".
    public static func remote(of status: RepoStatus?) -> String? {
        guard let upstream = status?.branch.upstream, let slash = upstream.firstIndex(of: "/") else { return nil }
        return String(upstream[..<slash])
    }

    /// The problem to show, if any: a missing folder, then a status error, then a failed push or pull
    /// (until what it was for is gone), then a failed fetch. A fetch that couldn't reach the remote
    /// isn't a problem: see `RepoSnapshot.remoteUnreachable`.
    public static func problem(_ item: RepoItem, failure: ActionFailure?) -> RepoProblem? {
        let snapshot = item.snapshot
        if let error = snapshot.refreshError {
            return error.kind == .pathMissing ? .unavailable : .failed(action: nil, error: error)
        }
        if let failure, isStillRelevant(failure, snapshot) {
            return .failed(action: failure.action, error: failure.error)
        }
        if let error = snapshot.fetchError, !snapshot.remoteUnreachable {
            return .failed(action: .fetch, error: error)
        }
        return nil
    }

    /// A failed push stops mattering once nothing is left to push; a failed pull once nothing is left to pull.
    static func isStillRelevant(_ failure: ActionFailure, _ snapshot: RepoSnapshot) -> Bool {
        switch failure.action {
        case .push: snapshot.ahead > 0 || snapshot.status?.branch.hasUpstream == false
        case .pull: snapshot.behind > 0
        case .commit, .discard: snapshot.changedFileCount > 0
        // Shown inline (side panel for revert, workspace banner for branch switch/stash), not on the row.
        case .revert, .switchBranch, .createBranch, .stash, .popStash, .applyStash, .dropStash, .merge: false
        // Shown in Changes while the merge is still there to finish.
        case .abortMerge, .resolveConflict: snapshot.status?.operationInProgress == .merge
        case .fetch: true
        }
    }

    public static func errorCopy(_ problem: RepoProblem, item: RepoItem) -> ErrorCopy? {
        guard case let .failed(action, error) = problem else { return nil }
        return ErrorCopy(error, action: action, remote: remote(of: item.snapshot.status) ?? (action == nil ? nil : "origin"))
    }

    /// "main", "detached at 1a2b3c4", or "main · merging" while an operation is unfinished.
    public static func branchLabel(_ status: RepoStatus?) -> String {
        guard let status else { return "" }
        var label = if let head = status.branch.head {
            head
        } else if let commit = status.branch.commit {
            String(localized: "detached at \(String(describing: commit.prefix(7)))")
        } else {
            String(localized: "no branch")
        }
        if let operation = status.operationInProgress {
            label += " · \(operation.progressLabel)"
        }
        return label
    }

    /// Branch title for the expanded header's branch switcher button ("Detached at a1b2c3d" when detached).
    public static func expandedBranchLabel(_ status: RepoStatus?) -> String {
        guard let status else { return "" }
        var label = if let head = status.branch.head {
            head
        } else if let commit = status.branch.commit {
            String(localized: "Detached at \(String(describing: commit.prefix(7)))")
        } else {
            String(localized: "no branch")
        }
        if let operation = status.operationInProgress {
            label += " · \(operation.progressLabel)"
        }
        return label
    }

    /// Why switching branches is unavailable (unfinished merge, rebase, cherry-pick, or revert).
    public static func branchDisabledReason(_ status: RepoStatus?) -> String? {
        guard let operation = status?.operationInProgress, operation != .bisect else { return nil }
        return String(localized: "Finish or abort the current \(String(describing: operation.displayName)) before switching branches.")
    }

    public static func rowModel(_ item: RepoItem, failure: ActionFailure?) -> RepoRowModel {
        let snapshot = item.snapshot
        let rowProblem: RepoRowModel.Problem? = switch problem(item, failure: failure) {
        case .unavailable: .unavailable
        case let .failed(action, error):
            .error(title: ErrorCopy.title(error, action: action, remote: remote(of: snapshot.status) ?? "origin"))
        case nil: nil
        }
        return RepoRowModel(
            name: item.repository.displayName,
            branch: branchLabel(snapshot.status),
            changes: snapshot.changedFileCount,
            ahead: snapshot.ahead,
            behind: snapshot.behind,
            problem: rowProblem,
            hasUpstream: snapshot.status.map(\.branch.hasUpstream) ?? true,
            path: abbreviatedPath(item.repository.path),
            isPinned: item.repository.isPinned,
            unreachableRemote: snapshot.remoteUnreachable ? remote(of: snapshot.status) ?? "origin" : nil
        )
    }

    /// The row's busy label: the running action, or "Checking…" before the first status (R10).
    public static func busyLabel(_ snapshot: RepoSnapshot) -> String? {
        if let action = snapshot.busyAction {
            return action.progressLabel
        }
        return snapshot.isChecking ? String(localized: "Checking…") : nil
    }

    /// What the owl beside the busy label acts out.
    public static func busyActivity(_ snapshot: RepoSnapshot) -> OwlActivity {
        snapshot.busyAction?.owlActivity ?? .working
    }

    /// The action the menu bar owl acts out, most visible first. Fetches are left out: background
    /// fetches run every few minutes, and the owl shouldn't fidget for them.
    public static func menuBarActivity(_ running: [RepoAction]) -> OwlActivity? {
        let shown: [RepoAction] = [
            .push, .pull, .merge, .commit, .revert, .switchBranch, .createBranch, .stash, .popStash, .applyStash, .discard,
            .dropStash,
        ]
        return shown.first(where: running.contains)?.owlActivity
    }

    /// The menu bar owl (R8). While the first statuses load, the owl is awake; with no repositories it sleeps.
    public static func owlState(_ summary: MenuBarSummary, isLoading: Bool, hasRepositories: Bool) -> OwlState {
        guard hasRepositories else { return .asleep }
        if isLoading {
            return .awake
        }
        return switch summary.state {
        case .error: .error
        case .changes: .awake
        case .push: .push
        case .pull: .pull
        case .clean: .asleep
        }
    }

    /// The menu bar's accessibility label, e.g. "Tawny, 11 changed files".
    public static func menuBarLabel(_ summary: MenuBarSummary, state: OwlState) -> String {
        var parts = ["Tawny"]
        switch state {
        case .error: parts.append(String(localized: "a repository needs attention"))
        case .push: parts.append(String(localized: "commits to push"))
        case .pull: parts.append(String(localized: "commits to pull"))
        case .asleep, .awake: break
        }
        if summary.changedFileCount > 0 {
            parts.append(countLabel(summary.changedFileCount, String(localized: "changed file")))
        }
        return parts.joined(separator: ", ")
    }

    /// "~/code/track-api" for paths in the home folder.
    public static func abbreviatedPath(_ url: URL) -> String {
        (url.path as NSString).abbreviatingWithTildeInPath
    }

    /// The footer's "Updated …" time: "just now", "5 min ago", "2 h ago", or a date.
    public static func updatedText(_ date: Date?, now: Date) -> String? {
        guard let date else { return nil }
        let seconds = max(0, now.timeIntervalSince(date))
        switch seconds {
        case ..<60: return String(localized: "just now")
        case ..<3600: return String(localized: "\(String(describing: Int(seconds / 60))) min ago")
        case ..<86400: return String(localized: "\(String(describing: Int(seconds / 3600))) h ago")
        default: return date.formatted(date: .abbreviated, time: .omitted)
        }
    }

    public static func autoFetchText(_ interval: AutoFetchInterval) -> String {
        interval == .off ? String(localized: "Auto-fetch off") : String(localized: "Auto-fetch every \(String(describing: interval.rawValue)) min")
    }

    /// The footer's auto-fetch text when groups may set their own intervals.
    @MainActor public static func autoFetchText(_ store: RepositoryStore) -> String {
        let intervals = Set(store.items.map { store.autoFetchInterval(for: $0.id) })
        guard intervals.count > 1 else { return autoFetchText(intervals.first ?? store.autoFetchInterval) }
        return String(localized: "Auto-fetch varies by group")
    }

    /// Success messages for the footer (R6): one sentence stating the result.
    public static func successMessage(
        _ action: RepoAction,
        name: String,
        before: RepoSnapshot,
        after: RepoSnapshot?
    ) -> String {
        let branch = before.status?.branch.head ?? String(localized: "the branch")
        switch action {
        case .fetch:
            let behind = after?.behind ?? 0
            return behind > 0 ? "\(name): \(countLabel(behind, "incoming commit"))." : String(localized: "\(String(describing: name)) is up to date.")
        case .pull:
            return before.behind > 0 ? String(localized: "Pulled \(String(describing: countLabel(before.behind, "commit"))) into \(String(describing: branch)).") : String(localized: "\(String(describing: name)) is up to date.")
        case .push:
            let upstream = after?.status?.branch.upstream ?? before.status?.branch.upstream ?? "origin"
            guard before.ahead > 0 else { return String(localized: "Pushed \(String(describing: branch)) to \(String(describing: upstream)).") }
            return String(localized: "Pushed \(String(describing: countLabel(before.ahead, "commit"))) to \(String(describing: upstream)).")
        case .commit:
            return String(localized: "Committed to \(String(describing: branch)).")
        case .discard:
            return String(localized: "Discarded changes.")
        case .revert:
            return String(localized: "Reverted a commit on \(String(describing: branch)).")
        default:
            return branchOrStashSuccessMessage(action, branch: branch, after: after)
        }
    }

    private static func branchOrStashSuccessMessage(
        _ action: RepoAction,
        branch: String,
        after: RepoSnapshot?
    ) -> String {
        switch action {
        case .switchBranch:
            String(localized: "Switched to \(String(describing: after?.status?.branch.head ?? "the branch")).")
        case .createBranch:
            String(localized: "Switched to new branch \(String(describing: after?.status?.branch.head ?? "the new branch")).")
        case .stash:
            String(localized: "Stashed changes on \(String(describing: branch)).")
        case .popStash:
            String(localized: "Popped stash.")
        case .applyStash:
            String(localized: "Applied stash.")
        case .dropStash:
            String(localized: "Dropped stash.")
        case .abortMerge:
            String(localized: "Aborted the merge on \(String(describing: branch)).")
        default:
            String(localized: "Done.")
        }
    }

    /// After Commit & Push: "Committed and pushed to origin/main."
    public static func commitAndPushMessage(after: RepoSnapshot?, branch: String?) -> String {
        let upstream = after?.status?.branch.upstream ?? branch.map { "origin/\($0)" } ?? "origin"
        return String(localized: "Committed and pushed to \(String(describing: upstream)).")
    }

    public static func countLabel(_ count: Int, _ singular: String, plural: String? = nil) -> String {
        if Bundle.main.preferredLocalizations.first?.hasPrefix("zh") == true {
            let label = NSLocalizedString(singular, comment: "Counted item")
            return "\(count) 个\(label)"
        }
        return "\(count) \(count == 1 ? singular : plural ?? singular + "s")"
    }
}

extension RepoAction {
    /// Progress labels name the action (design README).
    var progressLabel: String {
        switch self {
        case .fetch: String(localized: "Fetching…")
        case .pull: String(localized: "Pulling…")
        case .push: String(localized: "Pushing…")
        case .commit: String(localized: "Committing…")
        case .discard: String(localized: "Discarding…")
        case .revert: String(localized: "Reverting…")
        case .switchBranch: String(localized: "Switching…")
        case .createBranch: String(localized: "Creating branch…")
        case .stash: String(localized: "Stashing…")
        case .popStash: String(localized: "Popping stash…")
        case .applyStash: String(localized: "Applying stash…")
        case .dropStash: String(localized: "Dropping stash…")
        case .merge: String(localized: "Merging…")
        case .abortMerge: String(localized: "Aborting merge…")
        case .resolveConflict: String(localized: "Resolving…")
        }
    }
}

extension RepoOperation {
    var progressLabel: String {
        switch self {
        case .merge: "merging"
        case .rebase: "rebasing"
        case .cherryPick: "cherry-picking"
        case .revert: "reverting"
        case .bisect: "bisecting"
        }
    }
}

extension RepoAction {
    /// The owl's animation while this runs.
    var owlActivity: OwlActivity {
        switch self {
        case .fetch: .fetch
        case .pull: .pull
        case .push: .push
        case .commit: .commit
        case .discard, .dropStash: .discard
        case .revert: .commit
        case .switchBranch, .createBranch: .switchBranch
        case .stash, .popStash, .applyStash: .stash
        case .merge: .merge
        case .abortMerge, .resolveConflict: .working
        }
    }
}
