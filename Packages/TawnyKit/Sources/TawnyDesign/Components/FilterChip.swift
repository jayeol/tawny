import SwiftUI

/// One Overview filter (All, Changed, Needs push, Needs pull): a segment of the glass filter track.
/// Exactly one in a group is selected, raised above the track. Every chip except All shows a count
/// (R4); a count of 0 stays enabled.
public struct FilterChip: View {
    let title: String
    /// What's shown, when the segment is too narrow for the title ("Push" for "Needs push").
    let shortTitle: String?
    let count: Int?
    let isSelected: Bool
    let action: () -> Void

    @FocusState private var isFocused: Bool
    @Environment(\.tawnyForcedInteraction) private var forced
    @State private var isHovered = false

    public init(
        _ title: String,
        shortTitle: String? = nil,
        count: Int? = nil,
        isSelected: Bool,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.shortTitle = shortTitle
        self.count = count
        self.isSelected = isSelected
        self.action = action
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        Button(action: action) {
            HStack(spacing: TawnySpace.s4) {
                Text(shortTitle ?? title)
                    .font(.system(size: 12, weight: .semibold))
                if let count {
                    Text(String(count))
                        .font(.system(size: 12, weight: .medium))
                        .monospacedDigit()
                        .opacity(0.6)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(isSelected ? TawnyColor.textPrimary : TawnyColor.textSecondary)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity)
            .frame(height: 26)
            .background {
                if isSelected {
                    Color.clear.tawnyGlass(.raised, cornerRadius: 7)
                } else if isHovered || forced == .hover {
                    shape.fill(TawnyColor.fillHover)
                }
            }
            .contentShape(shape)
            .tawnyFocusRing(isFocused || forced == .focus, cornerRadius: 7)
        }
        .buttonStyle(.plain)
        .focused($isFocused)
        .focusEffectDisabled()
        .trackingHover($isHovered)
        .accessibilityLabel(count.map { "\(title), \($0)" } ?? title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
