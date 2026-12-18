import SwiftUI

/// One file a commit changed: status marker, path, line counts and a chevron, as it opens its diff.
public struct CommitFileRow: View {
    let model: FileRowModel
    let isFocused: Bool
    let onSelect: () -> Void
    @Environment(\.tawnyForcedInteraction) private var forced
    @State private var isHovered = false

    public init(_ model: FileRowModel, isFocused: Bool = false, onSelect: @escaping () -> Void = {}) {
        self.model = model
        self.isFocused = isFocused
        self.onSelect = onSelect
    }

    public var body: some View {
        let (directory, file) = model.directoryAndFile
        HStack(spacing: TawnySpace.s8) {
            StatusMarker(model.status)
            HStack(spacing: 0) {
                Text(directory)
                    .foregroundStyle(TawnyColor.textSecondary)
                    .truncationMode(.tail)
                Text(file)
                    .foregroundStyle(TawnyColor.textPrimary)
                    .strikethrough(model.status == .deleted, color: TawnyColor.danger.opacity(0.6))
                    .layoutPriority(1)
            }
            .font(TawnyType.path.font)
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let note = model.note {
                Text(note)
                    .font(TawnyType.meta.font)
                    .foregroundStyle(TawnyColor.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.head)
            }
            HStack(spacing: TawnySpace.s6) {
                if let additions = model.additions, additions > 0 {
                    Text("+\(additions)").foregroundStyle(TawnyColor.success)
                }
                if let deletions = model.deletions, deletions > 0 {
                    Text("−\(deletions)").foregroundStyle(TawnyColor.danger)
                }
            }
            .font(TawnyType.mono.font)
            .monospacedDigit()
            .accessibilityHidden(true)
            Image(systemName: "chevron.right")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(TawnyColor.textTertiary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, TawnySpace.s6)
        .frame(height: TawnySize.fileRowHeight)
        .background(
            isHovered || forced == .hover ? TawnyColor.fillHover : .clear,
            in: RoundedRectangle(cornerRadius: TawnyRadius.sm)
        )
        .tawnyFocusRing(isFocused || forced == .focus, cornerRadius: TawnyRadius.sm, inset: 0)
        .contentShape(Rectangle())
        .onTapGesture(perform: onSelect)
        .trackingHover($isHovered)
        .help(model.note.map { "\(model.path)\n\($0)" } ?? model.path)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(model.status.name), \(model.path)\(model.note.map { ", \($0)" } ?? "")\(countsDescription)")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint(String(localized: "Shows the file’s diff"))
        .accessibilityAction { onSelect() }
    }

    private var countsDescription: String {
        var parts: [String] = []
        if let additions = model.additions, additions > 0 {
            parts.append(String(localized: "\(String(describing: additions)) added"))
        }
        if let deletions = model.deletions, deletions > 0 {
            parts.append(String(localized: "\(String(describing: deletions)) removed"))
        }
        return parts.isEmpty ? "" : ", " + parts.joined(separator: ", ")
    }
}
