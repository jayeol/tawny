import SwiftUI
import TawnyCore
import TawnyDesign

/// The commit message. Kept per repository; ⌘↩ commits and ⇧⌘↩ commits and pushes (spec 8.4).
struct CommitMessageField: View {
    let model: PopoverModel
    let item: RepoItem
    let focus: FocusState<PopoverFocus?>.Binding

    var body: some View {
        let id = item.id
        let isFocused = focus.wrappedValue == .commitMessage(id)
        let message = model.draft(id).message
        HStack(alignment: .firstTextBaseline, spacing: TawnySpace.s6) {
            TextField(
                String(localized: "Commit message"),
                text: Binding(get: { model.draft(id).message }, set: { model.setMessage($0, for: id) }),
                prompt: Text(String(localized: "Commit message…")).foregroundStyle(TawnyColor.textTertiary),
                axis: .vertical
            )
            .lineLimit(1 ... 4)
            .textFieldStyle(.plain)
            .font(TawnyType.input.font)
            .foregroundStyle(TawnyColor.textPrimary)
            .focused(focus, equals: .commitMessage(id))
            .disabled(!model.canStart(item))
            .accessibilityIdentifier("commit-message")
            .onKeyPress(.return, phases: .down) { press in
                guard press.modifiers.contains(.command) else { return .ignored }
                model.commit(id, andPush: press.modifiers.contains(.shift) && CommitActions.canPush(item))
                return .handled
            }
            // ⌘Z right after a suggestion puts back what was there; otherwise the field's own undo.
            .onKeyPress(characters: ["z"], phases: .down) { press in
                guard press.modifiers == .command, model.undoSuggestion(id) else { return .ignored }
                return .handled
            }
            if !message.isEmpty, isFocused {
                Text("⌘↩")
                    .font(TawnyType.meta.font)
                    .foregroundStyle(TawnyColor.textTertiary)
                    .accessibilityHidden(true)
            }
            if model.showsSuggestMessage {
                SuggestMessageButton(model: model, item: item)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
            }
        }
        .padding(.horizontal, TawnySpace.s8)
        .padding(.vertical, 5)
        .frame(minHeight: 30)
        .background(TawnyColor.background.opacity(0.7), in: RoundedRectangle(cornerRadius: TawnyRadius.md, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: TawnyRadius.md, style: .continuous)
                .strokeBorder(isFocused ? Color.clear : TawnyColor.controlBorder, lineWidth: 0.5)
        }
        .tawnyFocusRing(isFocused, cornerRadius: TawnyRadius.md, inset: 0)
    }
}

/// Suggest Message at the end of the commit field (Phase 23): a sparkle button, or a spinner and
/// Cancel while the model writes.
struct SuggestMessageButton: View {
    let model: PopoverModel
    let item: RepoItem

    var body: some View {
        let id = item.id
        if model.suggestion(id) == .running {
            HStack(spacing: TawnySpace.s4) {
                ProgressView()
                    .controlSize(.mini)
                    .accessibilityLabel(String(localized: "Writing a suggestion"))
                TawnyButton(String(localized: "Cancel"), kind: .plain, size: .small) { model.cancelSuggestion(id) }
                    .help(String(localized: "Stop writing the suggestion (⌥⌘M)"))
                    .accessibilityIdentifier("cancel-suggestion")
            }
        } else {
            let blocker = model.suggestBlocker(item)
            TawnyButton(systemImage: "sparkles", label: String(localized: "Suggest Message")) { model.suggestMessage(id) }
                .disabled(blocker != nil)
                .help(blocker ?? String(localized: "Suggest a message for the selected files (⌥⌘M)"))
                .accessibilityIdentifier("suggest-message")
        }
    }
}

/// Under the commit field: why a suggestion failed, or that secrets were left out of it.
struct SuggestionStatus: View {
    let model: PopoverModel
    let item: RepoItem

    var body: some View {
        let id = item.id
        switch model.suggestion(id) {
        case let .failed(error):
            if let copy = PopoverModel.failureCopy(error) {
                InlineFeedback(.warning, title: copy.title, message: copy.message, details: copy.details) {
                    if copy.opensSettings {
                        TawnyButton(String(localized: "Open Settings"), size: .small) { model.openCommitMessageSettings() }
                    }
                    TawnyButton(String(localized: "Dismiss"), kind: .plain, size: .small) { model.dismissSuggestionFailure(id) }
                }
                .accessibilityIdentifier("suggestion-error")
            }
        case let .suggested(_, _, secretCount):
            if let note = PopoverModel.secretNote(secretCount) {
                Label(note, systemImage: "lock")
                    .font(TawnyType.meta.font)
                    .foregroundStyle(TawnyColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("suggestion-secret-note")
            }
        case .running, nil:
            EmptyView()
        }
    }
}
