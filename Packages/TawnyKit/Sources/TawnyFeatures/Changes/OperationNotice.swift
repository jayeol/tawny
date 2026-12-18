import SwiftUI
import TawnyCore
import TawnyDesign
import TawnyGit

/// An unfinished merge, rebase, cherry-pick, revert or bisect: what it means here and how to get out of it.
/// Tawny finishes merges, cherry-picks and reverts by committing every file, and leaves the rest to Git.
struct OperationNotice: View {
    let model: PopoverModel
    let item: RepoItem
    let operation: RepoOperation

    var body: some View {
        let copy = Self.copy(operation, conflicts: item.snapshot.status?.changes.count(where: { $0.kind == .conflicted }) ?? 0)
        InlineFeedback(.info, title: copy.title, message: copy.message) {
            if operation == .merge {
                // Phase 22: Tawny aborts merges itself.
                TawnyButton(
                    String(localized: "Abort Merge…"),
                    kind: .plain,
                    size: .small,
                    loadingTitle: model.pending[item.id] == .action(.abortMerge) ? String(localized: "Aborting merge…") : nil
                ) {
                    model.abortMerge(item.id)
                }
                .disabled(!model.canStart(item))
                .help(String(localized: "Cancel the merge and go back to how the branch was before it"))
                .accessibilityIdentifier("abort-merge-button")
            } else {
                TawnyButton(String(localized: "Open in Terminal"), systemImage: "terminal", kind: .plain, size: .small) {
                    model.open(item.id, in: .terminal)
                }
            }
        }
        .accessibilityIdentifier("operation-notice")
    }

    static func copy(_ operation: RepoOperation, conflicts: Int = 0) -> (title: String, message: String) {
        switch operation {
        case .merge:
            (
                String(localized: "Merge in progress"),
                conflicts > 0
                    ? String(localized: "Resolve the \(String(describing: conflicts == 1 ? "conflicted file" : "\(conflicts) conflicted files")) below: keep a side, ")
                    + String(localized: "or edit in your editor and mark it resolved. Then commit every file to finish the merge.")
                    : String(localized: "Commit every file to finish the merge, or abort it to go back.")
            )
        case .cherryPick:
            (
                String(localized: "Cherry-pick in progress"),
                String(localized: "Resolve any conflicts, then commit every file to finish it. ")
                    + String(localized: "To cancel it, run `git cherry-pick --abort` in Terminal.")
            )
        case .revert:
            (
                String(localized: "Revert in progress"),
                String(localized: "Resolve any conflicts, then commit every file to finish it. ")
                    + String(localized: "To cancel it, run `git revert --abort` in Terminal.")
            )
        case .rebase:
            (
                String(localized: "Rebase in progress"),
                String(localized: "Tawny doesn’t commit during a rebase. Continue it with `git rebase --continue` ")
                    + String(localized: "or cancel it with `git rebase --abort`, in Terminal or your editor.")
            )
        case .bisect:
            (String(localized: "Bisect in progress"), String(localized: "When you’re done, run `git bisect reset` in Terminal to go back to your branch."))
        }
    }
}
