import Foundation
import Observation
import TawnyCore
import TawnyGit

/// Merge Into Current Branch… (Phase 22): what merging a branch would bring in, how to merge it, then
/// the merge itself. The popover shows it in the expanded repository; the graph window as a sheet.
@MainActor
@Observable
public final class MergeSheetModel {
    public enum State: Equatable {
        case loading
        case loaded(MergePreview)
        case failed(GitError)
    }

    /// How a merge that ran ended.
    public enum Outcome: Equatable {
        case merged(MergeResult, MergePreview)
        /// It stopped on conflicts; the merge is in progress. `stashed`: the changes stashed for it stay there.
        case conflicted(paths: [String], message: String, stashed: Bool)
    }

    public let repositoryID: UUID
    public let source: MergeSource
    /// The branch merged into, as known when the sheet opened (the preview reads it again).
    public let currentBranch: String?
    public internal(set) var state: State = .loading
    public var mode: MergeMode = .fastForwardWhenPossible
    public var message = ""
    public internal(set) var isMerging = false
    /// Why the last merge attempt failed, other than on conflicts.
    public internal(set) var error: GitError?

    @ObservationIgnored let store: RepositoryStore

    public init(repositoryID: UUID, source: MergeSource, currentBranch: String?, store: RepositoryStore) {
        self.repositoryID = repositoryID
        self.source = source
        self.currentBranch = currentBranch
        self.store = store
    }

    public var preview: MergePreview? {
        if case let .loaded(preview) = state {
            return preview
        }
        return nil
    }

    public func load() async {
        do throws(GitError) {
            let preview = try await store.mergePreview(repositoryID, source: source, limit: MergePresentation.commitLimit)
            mode = preview.defaultMode
            message = preview.defaultMessage
            state = .loaded(preview)
        } catch {
            guard error.kind != .cancelled else { return }
            state = .failed(error)
        }
    }

    /// Why `mode` can't be chosen, or `nil` when it can.
    public func unavailableReason(_ mode: MergeMode) -> String? {
        guard let preview else { return nil }
        return MergePresentation.unavailableReason(mode, preview)
    }

    /// Whether the message is used: only a merge commit has one.
    public var usesMessage: Bool {
        preview?.makesCommit(mode) ?? false
    }

    public var canMerge: Bool {
        guard let preview, !preview.isUpToDate, !isMerging, unavailableReason(mode) == nil else { return false }
        return !usesMessage || !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// Uncommitted changes are in the way: offer Stash and Merge.
    public var offersStash: Bool {
        if case .localChangesWouldBeOverwritten = error?.kind {
            return true
        }
        return false
    }

    /// Runs the merge. `nil` when it failed (`error` says why) or couldn't start.
    public func merge(stashingChanges: Bool = false) async -> Outcome? {
        guard let preview, !isMerging, stashingChanges || canMerge else { return nil }
        isMerging = true
        error = nil
        defer { isMerging = false }
        let message = usesMessage ? message.trimmingCharacters(in: .whitespacesAndNewlines) : ""
        do throws(GitError) {
            let result = try await store.merge(
                repositoryID, source: source, mode: mode, message: message, stashingChanges: stashingChanges
            )
            return .merged(result, preview)
        } catch {
            if case let .mergeConflict(paths) = error.kind {
                return .conflicted(
                    paths: paths,
                    message: message.isEmpty ? preview.defaultMessage : message,
                    stashed: stashingChanges
                )
            }
            if error.kind != .cancelled {
                self.error = error
            }
            return nil
        }
    }
}

/// The merge sheet's wording (design README: sentence case, Git's vocabulary, no first person).
public enum MergePresentation {
    /// Incoming commits listed before "and N more".
    public static let commitLimit = 20

    /// The menu item: `Merge “feature/login” into main…`.
    public static func menuTitle(_ branch: String, into current: String?) -> String {
        String(localized: "Merge “\(String(describing: branch))” into \(String(describing: current ?? "HEAD"))…")
    }

    /// The sheet's title, without the ellipsis.
    public static func title(_ branch: String, into current: String?) -> String {
        String(localized: "Merge “\(String(describing: branch))” into \(String(describing: current ?? "HEAD"))")
    }

    /// "3 commits from feature/login · main has 1 it doesn’t", or "… · main can fast-forward".
    public static func summary(_ preview: MergePreview) -> String {
        let current = preview.currentBranch ?? "HEAD"
        if preview.isUpToDate {
            return String(localized: "\(String(describing: current)) already has every commit from \(String(describing: preview.source.name)).")
        }
        let incoming = OverviewPresentation.countLabel(preview.incomingCount, "commit")
        let other = preview.currentOnlyCount == 0
            ? String(localized: "\(String(describing: current)) can fast-forward")
            : String(localized: "\(String(describing: current)) has \(String(describing: preview.currentOnlyCount)) it doesn’t")
        return String(localized: "\(String(describing: incoming)) from \(String(describing: preview.source.name)) · \(String(describing: other))")
    }

    public static func modeTitle(_ mode: MergeMode) -> String {
        switch mode {
        case .fastForwardWhenPossible: String(localized: "Fast-forward when possible")
        case .mergeCommit: String(localized: "Create a merge commit")
        case .fastForwardOnly: String(localized: "Fast-forward only")
        }
    }

    /// What `mode` does here, or why it can't.
    public static func modeDetail(_ mode: MergeMode, _ preview: MergePreview) -> String {
        if let reason = unavailableReason(mode, preview) {
            return reason
        }
        let current = preview.currentBranch ?? "HEAD"
        switch mode {
        case .fastForwardWhenPossible:
            return preview.canFastForward
                ? String(localized: "Moves \(String(describing: current)) to \(String(describing: preview.source.name)). No merge commit.")
                : String(localized: "Both have new commits, so this creates a merge commit.")
        case .mergeCommit:
            return String(localized: "Records the merge as a commit, even when \(String(describing: current)) could fast-forward.")
        case .fastForwardOnly:
            return String(localized: "Moves \(String(describing: current)) to \(String(describing: preview.source.name)). No merge commit.")
        }
    }

    static func unavailableReason(_ mode: MergeMode, _ preview: MergePreview) -> String? {
        guard mode == .fastForwardOnly, !preview.isUpToDate, !preview.canFastForward else { return nil }
        let current = preview.currentBranch ?? "HEAD"
        return String(localized: "Not possible: \(String(describing: current)) has \(String(describing: OverviewPresentation.countLabel(preview.currentOnlyCount, "commit"))) ")
            + String(localized: "\(String(describing: preview.source.name)) doesn’t.")
    }

    /// The footer after a merge: "Merged feature/login into main, a1b2c3d."
    public static func successMessage(_ result: MergeResult, _ preview: MergePreview) -> String {
        let current = preview.currentBranch ?? "HEAD"
        let branch = preview.source.name
        let done = switch result.kind {
        case .merged: String(localized: "Merged \(String(describing: branch)) into \(String(describing: current)), \(String(describing: result.shortHead)).")
        case .fastForwarded: String(localized: "Fast-forwarded \(String(describing: current)) to \(String(describing: branch)).")
        case .upToDate: String(localized: "\(String(describing: current)) already has every commit from \(String(describing: branch)).")
        }
        switch result.stash {
        case .none, .restored:
            return done
        case .conflicted:
            return done + String(localized: " Your stashed changes conflicted with it and are still in the stash.")
        }
    }

    /// The footer when a merge stopped on conflicts: short, as the footer is one line. Changes says the rest.
    public static func conflictMessage(paths: [String], stashed: Bool) -> String {
        let files = paths.isEmpty ? "" : String(localized: " in \(String(describing: OverviewPresentation.countLabel(paths.count, "file")))")
        return stashed ? String(localized: "Conflicts\(String(describing: files)). Your changes are in the stash.") : String(localized: "The merge stopped with conflicts\(String(describing: files)).")
    }
}
