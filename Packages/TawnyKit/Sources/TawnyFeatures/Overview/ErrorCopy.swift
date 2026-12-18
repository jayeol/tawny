import Foundation
import TawnyCore
import TawnyGit

/// User-facing wording for a failed Git operation (spec 10.3): what failed (`title`), then the
/// likely reason and what to do next (`message`). Raw output stays behind "Technical details".
///
/// Copy rules from the design README: sentence case, address the user as "you", Tawny never speaks
/// in the first person, name things the way Git does, and set commands in `backticks` (shown in mono).
public struct ErrorCopy: Equatable, Sendable {
    public var title: String
    public var message: String

    /// - Parameters:
    ///   - action: What was running. `nil` means reading the repository's status.
    ///   - remote: The remote involved, e.g. "origin", when known.
    public init(_ error: GitError, action: RepoAction?, remote: String? = nil) {
        title = Self.title(error, action: action, remote: remote)
        message = Self.message(error, action: action)
    }

    // One case per RepoAction.
    // swiftlint:disable:next cyclomatic_complexity
    static func title(_ error: GitError, action: RepoAction?, remote: String?) -> String {
        let fromRemote = remote.map { String(localized: " from \(String(describing: $0))") } ?? ""
        let toRemote = remote.map { String(localized: " to \(String(describing: $0))") } ?? ""
        switch action {
        case .fetch: return String(localized: "Couldn’t fetch\(String(describing: fromRemote))")
        case .pull: return String(localized: "Couldn’t pull\(String(describing: fromRemote))")
        case .push: return String(localized: "Couldn’t push\(String(describing: toRemote))")
        case .commit: return String(localized: "Couldn’t commit")
        case .discard: return String(localized: "Couldn’t discard changes")
        case .revert: return String(localized: "Couldn’t revert the commit")
        case .switchBranch: return String(localized: "Couldn’t switch branches")
        case .createBranch: return String(localized: "Couldn’t create branch")
        case .stash: return String(localized: "Couldn’t stash changes")
        case .popStash: return String(localized: "Couldn’t pop stash")
        case .applyStash: return String(localized: "Couldn’t apply stash")
        case .dropStash: return String(localized: "Couldn’t drop stash")
        case .merge: return String(localized: "Couldn’t merge")
        case .abortMerge: return String(localized: "Couldn’t abort the merge")
        case .resolveConflict: return String(localized: "Couldn’t resolve the conflict")
        case nil:
            if error.kind == .notARepository {
                return String(localized: "Not a Git repository")
            }
            return String(localized: "Couldn’t read this repository")
        }
    }

    // One case per Git error kind, each with its own sentence.
    // swiftlint:disable:next cyclomatic_complexity function_body_length
    static func message(_ error: GitError, action: RepoAction?) -> String {
        switch error.kind {
        case .gitNotFound:
            String(localized: "Git isn’t installed where Tawny looks for it. Install the Command Line Tools with ")
                + String(localized: "`xcode-select --install`, then try again.")
        case .pathMissing:
            String(localized: "The folder was moved, renamed or deleted. Locate it, or remove it from Tawny.")
        case .notARepository:
            String(localized: "This folder no longer contains a Git repository. Locate the right folder, or remove it from Tawny.")
        case .authenticationFailed:
            String(localized: "The remote asked for a username and password or token. Sign in once in Terminal ")
                + String(localized: "or with your credential helper, then try again.")
        case .sshKeyRejected:
            String(localized: "The server rejected your SSH key. Check that the key is loaded with `ssh-add -l`, then try again.")
        case .hostKeyVerificationFailed:
            String(localized: "The server’s SSH host key isn’t trusted yet, or it has changed. Connect once in Terminal ")
                + String(localized: "to check and accept it, then try again.")
        case .certificateUntrusted:
            String(localized: "The server’s HTTPS certificate isn’t trusted. It may have expired, be self-signed, or be missing ")
                + String(localized: "intermediate certificates. Ask the server’s administrator to renew or fix it, then try again.")
        case .networkUnavailable:
            String(localized: "The remote couldn’t be reached. Check your internet connection or VPN, then try again.")
        case .remoteRepositoryNotFound:
            String(localized: "The remote URL doesn’t point to a repository you can access. Check it with `git remote -v`.")
        case .pushRejected:
            String(localized: "The remote has commits you don’t have yet. Pull first, then push again.")
        case let .mergeConflict(paths):
            switch action {
            case .revert:
                String(localized: "The revert stopped with conflicts\(String(describing: inFiles(paths))). Resolve them in your editor, ")
                    + String(localized: "then commit every file to finish it.")
            case .popStash:
                String(localized: "Popping the stash stopped with conflicts\(String(describing: inFiles(paths))). ")
                    + String(localized: "The stash was kept in place — resolve the conflicts in your editor.")
            case .applyStash:
                String(localized: "Applying the stash stopped with conflicts\(String(describing: inFiles(paths))). ")
                    + String(localized: "Resolve them in your editor.")
            case .merge:
                String(localized: "The merge stopped with conflicts\(String(describing: inFiles(paths))). Resolve them in Changes or your editor, ")
                    + String(localized: "then commit every file to finish it.")
            default:
                String(localized: "The pull stopped with conflicts\(String(describing: inFiles(paths))). Resolve them in your editor, then commit.")
            }
        case let .localChangesWouldBeOverwritten(paths):
            localChangesMessage(paths: paths, action: action)
        case .divergentBranches:
            String(localized: "Your branch and its remote both have new commits, and Git needs to know how to combine them. ")
                + String(localized: "Choose with `git config pull.rebase false` (merge) or `true` (rebase), then pull again.")
        case let .operationInProgress(operation):
            operationMessage(operation, action: action)
        case .noUpstream:
            action == .pull
                ? String(localized: "This branch doesn’t track a remote branch, so there’s nothing to pull from.")
                : String(localized: "This branch doesn’t track a remote branch yet.")
        case .upstreamMismatch:
            String(localized: "This branch was renamed but still tracks its old remote branch. Push it under its new name ")
                + String(localized: "with `git push -u origin HEAD`, or rename it back.")
        case .noRemote:
            String(localized: "This repository has no remote. Add one with `git remote add origin <url>`.")
        case .nothingToCommit:
            action == .revert
                ? String(localized: "Its changes are already undone on this branch, so there’s nothing to revert.")
                : String(localized: "There are no changes in the selected files.")
        case .emptyMessage:
            String(localized: "Write a commit message first.")
        case .indexLocked:
            String(localized: "Another Git process is using this repository. Wait for it to finish, then try again.")
        case .permissionDenied:
            String(localized: "Git couldn’t read or write a file here. Check the folder’s permissions.")
        case .hookFailed:
            String(localized: "A Git hook stopped the operation. Its output is under Technical details.")
        case .cannotRevertMerge:
            String(localized: "Reverting a merge means choosing which side to keep, which Tawny leaves to Git. ")
                + String(localized: "Run `git revert -m 1 <commit>` in Terminal to keep the branch it was merged into.")
        case .invalidBranchName:
            String(localized: "That branch name isn’t valid in Git. Avoid spaces, `..`, `~`, `^`, `:` and leading dashes, then try again.")
        case .branchAlreadyExists:
            String(localized: "A branch with that name already exists. Choose a different name, or switch to it from the list.")
        case .branchNotFound:
            String(localized: "That branch no longer exists. Refresh the list and try again.")
        case .nothingToStash:
            String(localized: "There are no local changes to stash.")
        case .stashNotFound:
            String(localized: "That stash no longer exists. Refresh the list and try again.")
        case .notFastForward:
            String(localized: "Both branches have new commits, so this can’t be a fast-forward. Choose a merge commit instead.")
        case .noMergeInProgress:
            String(localized: "There’s no merge in progress any more. Refresh to see the current state.")
        case .notConflicted:
            String(localized: "That file isn’t conflicted any more. Refresh to see the current state.")
        case .timedOut:
            String(localized: "Git took too long to respond. Check your connection, then try again.")
        case .cancelled:
            String(localized: "The operation was cancelled.")
        case .unknown:
            String(localized: "Git reported an error. Its output is under Technical details.")
        }
    }

    private static func operationMessage(_ operation: RepoOperation?, action: RepoAction?) -> String {
        switch (operation, action) {
        case (.merge?, .commit), (.cherryPick?, .commit), (.revert?, .commit):
            // Only possible if the files changed between choosing and committing.
            return String(localized: "A \(String(describing: operation?.displayName ?? "merge")) is in progress, so the commit has to include every changed file. ")
                + String(localized: "Select all files, then commit.")
        case (.rebase?, _):
            return String(localized: "A rebase is in progress. Continue it with `git rebase --continue` or cancel it with ")
                + String(localized: "`git rebase --abort`, in Terminal or your editor.")
        default:
            let name = operation.map { "A \($0.displayName)" } ?? String(localized: "Another Git operation")
            return String(localized: "\(String(describing: name)) is in progress. Finish or abort it in your editor or Terminal first.")
        }
    }

    private static func localChangesMessage(paths: [String], action: RepoAction?) -> String {
        if action == .switchBranch {
            let target = switch paths.count {
            case 0: String(localized: "Your local changes")
            case 1: String(localized: "Your changes to `\(String(describing: paths[0]))`")
            default: String(localized: "Your changes to \(String(describing: paths.count)) files")
            }
            return String(localized: "\(String(describing: target)) would be overwritten by switching. Commit or stash them first.")
        }
        if action == .merge {
            return String(localized: "Merging would overwrite your uncommitted changes\(String(describing: inFiles(paths))). ")
                + String(localized: "Commit them first, or stash them for the merge and put them back after.")
        }
        let verb = switch action {
        case .revert: String(localized: "Reverting")
        case .popStash: String(localized: "Popping this stash")
        case .applyStash: String(localized: "Applying this stash")
        case .merge: String(localized: "Merging")
        default: String(localized: "Pulling")
        }
        return String(localized: "\(String(describing: verb)) would overwrite your uncommitted changes\(String(describing: inFiles(paths))). ")
            + String(localized: "Commit or discard them first.")
    }

    private static func inFiles(_ paths: [String]) -> String {
        switch paths.count {
        case 0: ""
        case 1: " in `\(paths[0])`"
        default: String(localized: " in \(String(describing: paths.count)) files")
        }
    }
}

extension RepoOperation {
    var displayName: String {
        switch self {
        case .merge: "merge"
        case .rebase: "rebase"
        case .cherryPick: "cherry-pick"
        case .revert: "revert"
        case .bisect: "bisect"
        }
    }
}
