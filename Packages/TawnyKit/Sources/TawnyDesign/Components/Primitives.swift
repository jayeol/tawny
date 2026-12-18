import SwiftUI

// MARK: - Interaction state

/// Forces a hover, pressed or focus look, so the gallery and snapshot tests can show every state
/// without a mouse. Real UI never sets it.
public enum TawnyInteraction: Sendable {
    case hover, pressed, focus
}

public extension EnvironmentValues {
    @Entry var tawnyForcedInteraction: TawnyInteraction?
}

extension EnvironmentValues {
    /// Whether this control itself has keyboard focus. SwiftUI's `isFocused` is also true for every
    /// view inside a focused container (a button inside a focused row), so controls track their own.
    @Entry var tawnyControlFocused = false
}

public extension View {
    func tawnyForcedInteraction(_ interaction: TawnyInteraction?) -> some View {
        environment(\.tawnyForcedInteraction, interaction)
    }
}

/// Hover tracking that respects a forced state.
struct HoverState: ViewModifier {
    @Binding var isHovered: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.onHover { hovering in
            withAnimation(TawnyMotion.animation(TawnyMotion.hover, reduceMotion: reduceMotion)) {
                isHovered = hovering
            }
        }
    }
}

public extension View {
    /// Tracks pointer hover, honouring Reduce Motion for the fade.
    func trackingHover(_ isHovered: Binding<Bool>) -> some View {
        modifier(HoverState(isHovered: isHovered))
    }

    /// The design's 2 px solid focus ring, drawn outside (`inset: -3`) or inside (`inset: 2`) the shape.
    func tawnyFocusRing(_ isVisible: Bool, cornerRadius: CGFloat, inset: CGFloat = -3) -> some View {
        overlay {
            if isVisible {
                RoundedRectangle(cornerRadius: cornerRadius - inset, style: .continuous)
                    .strokeBorder(TawnyColor.focusRing, lineWidth: 2)
                    .padding(inset)
                    .allowsHitTesting(false)
            }
        }
    }
}

// MARK: - Spinner

/// Tawny's progress indicator: the owl acting out what's happening (see `OwlActivity`), in the
/// current text colour (white on a primary button). Under Reduce Motion it holds still.
public struct TawnySpinner: View {
    let activity: OwlActivity
    let size: CGFloat

    public init(_ activity: OwlActivity = .working, size: CGFloat = 14) {
        self.activity = activity
        self.size = size
    }

    public var body: some View {
        OwlActivityView(activity, height: size)
    }
}

// MARK: - Checkbox

/// Include-in-commit checkbox: 14 px, `radius-xs`, `accent` when checked.
/// Use as `Toggle(isOn:) { Text("Include …") }.toggleStyle(.tawnyCheckbox)`; the label is spoken, not shown.
public struct TawnyCheckboxStyle: ToggleStyle {
    /// Some but not all of a group is on (a select-all box): drawn with a dash, like `:indeterminate`.
    /// Clicking turns the whole group on.
    var isMixed = false

    public init(isMixed: Bool = false) {
        self.isMixed = isMixed
    }

    public func makeBody(configuration: Configuration) -> some View {
        let isFilled = configuration.isOn || isMixed
        Button { configuration.isOn = isMixed ? true : !configuration.isOn } label: {
            ZStack {
                RoundedRectangle(cornerRadius: TawnyRadius.xs)
                    .fill(isFilled ? TawnyColor.accent : TawnyColor.surface)
                RoundedRectangle(cornerRadius: TawnyRadius.xs)
                    .strokeBorder(isFilled ? TawnyColor.accent : TawnyColor.textTertiary, lineWidth: 1)
                if isMixed {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(TawnyColor.onAccent)
                        .frame(width: 7, height: 1.75)
                } else if configuration.isOn {
                    Image(systemName: "checkmark")
                        .font(.system(size: 8, weight: .heavy))
                        .foregroundStyle(TawnyColor.onAccent)
                }
            }
            .frame(width: 14, height: 14)
            .modifier(ConditionalShadow(isOn: isFilled))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .labelsHidden()
        // VoiceOver sees a standard checkbox with the Toggle's label.
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
        .accessibilityValue(isMixed ? "mixed" : "")
    }

    private struct ConditionalShadow: ViewModifier {
        let isOn: Bool
        func body(content: Content) -> some View {
            if isOn {
                content.tawnyShadow(TawnyShadow.control)
            } else {
                content
            }
        }
    }
}

public extension ToggleStyle where Self == TawnyCheckboxStyle {
    static var tawnyCheckbox: TawnyCheckboxStyle {
        TawnyCheckboxStyle()
    }
}

// MARK: - Status markers and dots

/// A file's change kind, as the marker shows it. The design covers M, A, D and ?; renames and
/// conflicts aren't designed yet (see doc/DEVELOPMENT_PLAN.md, Phase 3 notes).
public enum FileStatus: String, Sendable, CaseIterable {
    case modified = "M"
    case added = "A"
    case deleted = "D"
    case untracked = "?"
    case renamed = "R"
    case conflicted = "U"

    public var name: String {
        switch self {
        case .modified: String(localized: "Modified")
        case .added: String(localized: "Added")
        case .deleted: String(localized: "Deleted")
        case .untracked: String(localized: "Untracked")
        case .renamed: String(localized: "Renamed")
        case .conflicted: String(localized: "Conflicted")
        }
    }

    var colors: (text: Color, fill: Color) {
        switch self {
        case .modified: (TawnyColor.warning, TawnyColor.warningFill)
        case .added: (TawnyColor.success, TawnyColor.successFill)
        case .deleted, .conflicted: (TawnyColor.danger, TawnyColor.dangerFill)
        case .untracked: (TawnyColor.neutral, TawnyColor.neutralFill)
        case .renamed: (TawnyColor.info, TawnyColor.infoFill)
        }
    }
}

/// The M / A / D / ? marker: letter on its tint, 18×16, `radius-xs`. Spoken as the full word.
public struct StatusMarker: View {
    let status: FileStatus

    public init(_ status: FileStatus) {
        self.status = status
    }

    public var body: some View {
        Text(status.rawValue)
            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
            .foregroundStyle(status.colors.text)
            .frame(width: 18, height: 16)
            .background(status.colors.fill, in: RoundedRectangle(cornerRadius: TawnyRadius.xs))
            .help(status.name)
            .accessibilityLabel(status.name)
    }
}
