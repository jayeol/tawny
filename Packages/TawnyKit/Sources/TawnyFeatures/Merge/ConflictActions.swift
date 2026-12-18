import Foundation
import SwiftUI
import TawnyDesign
import TawnyGit

/// Under a conflicted file while a merge is in progress (Phase 22): open it, take one side whole, or
/// mark it resolved once its conflict markers are gone. No merge editor: editing happens in the editor.
struct ConflictActions: View {
    let model: PopoverModel
    let id: UUID
    let change: FileChange

    var body: some View {
        let enabled = model.item(id).map(model.canStart) ?? false
        let markersLeft = model.conflictMarkersLeft(id, change)
        let editor = model.editor(for: id)
        HStack(spacing: TawnySpace.s2) {
            if FileManager.default.fileExists(atPath: model.fileURL(id, change)?.path ?? "") {
                TawnyButton(String(localized: "Open"), kind: .plain, size: .small) { model.openFile(id, change) }
                    .help(editor.map { String(localized: "Open in \(String(describing: $0.name))") } ?? String(localized: "Show in Finder"))
                    .accessibilityLabel(editor.map { String(localized: "Open \(String(describing: change.path)) in \(String(describing: $0.name))") } ?? String(localized: "Show \(String(describing: change.path)) in Finder"))
                    .accessibilityIdentifier("conflict-open-\(change.path)")
                dot
            }
            TawnyButton(String(localized: "Keep Ours"), kind: .plain, size: .small) { model.resolveConflict(id, change, keeping: .ours) }
                .disabled(!enabled)
                .help(Self.keepHelp(change.conflict, side: .ours))
                .accessibilityLabel(String(localized: "Keep ours for \(String(describing: change.path))"))
                .accessibilityIdentifier("keep-ours-\(change.path)")
            dot
            TawnyButton(String(localized: "Keep Theirs"), kind: .plain, size: .small) { model.resolveConflict(id, change, keeping: .theirs) }
                .disabled(!enabled)
                .help(Self.keepHelp(change.conflict, side: .theirs))
                .accessibilityLabel(String(localized: "Keep theirs for \(String(describing: change.path))"))
                .accessibilityIdentifier("keep-theirs-\(change.path)")
            dot
            TawnyButton(String(localized: "Mark Resolved"), kind: .plain, size: .small) { model.markResolved(id, change) }
                .disabled(!enabled || markersLeft)
                .help(
                    markersLeft ? String(localized: "Remove the conflict markers (<<<<<<<, =======, >>>>>>>) first.") :
                        String(localized: "Use the file as it is now")
                )
                .accessibilityLabel(String(localized: "Mark \(String(describing: change.path)) resolved"))
                .accessibilityIdentifier("mark-resolved-\(change.path)")
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
    }

    private var dot: some View {
        Text("·")
            .font(TawnyType.meta.font)
            .foregroundStyle(TawnyColor.textTertiary)
            .accessibilityHidden(true)
    }

    /// What keeping a side does to this file, including when that side deleted it.
    static func keepHelp(_ conflict: ConflictKind?, side: ConflictSide) -> String {
        let deletes = switch (conflict, side) {
        case (.deletedByUs?, .ours), (.deletedByThem?, .theirs), (.bothDeleted?, _),
             (.addedByUs?, .theirs), (.addedByThem?, .ours):
            true
        default:
            false
        }
        let whose = side == .ours ? String(localized: "the current branch’s") : String(localized: "the merged branch’s")
        return deletes ? String(localized: "Delete the file, as \(String(describing: side == .ours ? "the current branch" : "the merged branch")) did")
            : String(localized: "Use \(String(describing: whose)) version of the whole file")
    }
}

/// Keep Ours, Keep Theirs and Mark Resolved in a conflicted file's context menu.
struct ConflictMenuItems: View {
    let model: PopoverModel
    let id: UUID
    let change: FileChange

    var body: some View {
        if model.showsConflictActions(id, change) {
            Divider()
            Button(String(localized: "Keep Ours"), systemImage: "arrow.left.square") { model.resolveConflict(id, change, keeping: .ours) }
            Button(String(localized: "Keep Theirs"), systemImage: "arrow.right.square") { model.resolveConflict(id, change, keeping: .theirs) }
            Button(String(localized: "Mark Resolved"), systemImage: "checkmark.circle") { model.markResolved(id, change) }
                .disabled(model.conflictMarkersLeft(id, change))
            Divider()
        }
    }
}

/// A merge whose conflicts all went the current branch's way: nothing is left changed, but its commit is.
struct MergeReadyNote: View {
    let branch: String?

    var body: some View {
        Text(String(localized: "Every conflict is resolved and no file differs from \(String(describing: branch ?? "HEAD")). Commit to finish the merge."))
            .font(TawnyType.meta.font)
            .foregroundStyle(TawnyColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// The merge sheet in the expanded repository, in place of the branch switcher.
struct PopoverMergeSheet: View {
    let model: PopoverModel
    let sheet: MergeSheetModel
    let id: UUID
    let focus: FocusState<PopoverFocus?>.Binding

    var body: some View {
        MergeSheetView(
            sheet: sheet,
            style: .popover,
            focus: focus,
            messageFocus: .mergeMessage(id),
            focusRequests: model.mergeFocusRequests,
            onCancel: { model.closeMerge(returningFocus: true, id: id) },
            onMerge: { model.performMerge(stashingChanges: $0) }
        )
        .padding(.top, TawnySpace.s4)
        .padding(.horizontal, Workspace.inset)
        .padding(.bottom, TawnySpace.s10)
    }
}
