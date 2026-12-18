import SwiftUI

/// One branch row's display data (Phase 14), plain text so `TawnyDesign` stays independent of `TawnyGit`.
public struct BranchRowModel: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let isCurrent: Bool
    public let isRemote: Bool
    public let age: String
    public let tooltip: String
    public let accessibilityLabel: String

    public init(
        id: String? = nil,
        name: String,
        isCurrent: Bool = false,
        isRemote: Bool = false,
        age: String = "",
        tooltip: String = "",
        accessibilityLabel: String = ""
    ) {
        self.id = id ?? (isRemote ? "remote:\(name)" : "local:\(name)")
        self.name = name
        self.isCurrent = isCurrent
        self.isRemote = isRemote
        self.age = age
        self.tooltip = tooltip.isEmpty ? name : tooltip
        if accessibilityLabel.isEmpty {
            var parts = [name]
            if isCurrent {
                parts.append(String(localized: "current branch"))
            } else if isRemote {
                parts.append(String(localized: "remote branch"))
            }
            if !age.isEmpty {
                parts.append(age)
            }
            self.accessibilityLabel = parts.joined(separator: ", ")
        } else {
            self.accessibilityLabel = accessibilityLabel
        }
    }
}

/// The clickable branch pill in an expanded repository's header (Phase 14).
public struct BranchButton: View {
    let title: String
    let isOpen: Bool
    let isDetached: Bool
    let disabledReason: String?
    let onTap: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.tawnyForcedInteraction) private var forced
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool
    @State private var isHovered = false
    @State private var focusedByPointer = false

    public init(
        title: String,
        isOpen: Bool = false,
        isDetached: Bool = false,
        disabledReason: String? = nil,
        onTap: @escaping () -> Void = {}
    ) {
        self.title = title
        self.isOpen = isOpen
        self.isDetached = isDetached
        self.disabledReason = disabledReason
        self.onTap = onTap
    }

    private var active: Bool {
        isEnabled && disabledReason == nil
    }

    private var hovered: Bool {
        active && (isHovered || forced == .hover)
    }

    public var body: some View {
        Button {
            guard active else { return }
            focusedByPointer = true
            onTap()
        } label: {
            HStack(spacing: TawnySpace.s4) {
                Image(systemName: isDetached ? "tag" : "arrow.branch")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(iconColor)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.system(size: 11, design: .monospaced))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .rotationEffect(.degrees(isOpen ? 180 : 0))
                    .animation(TawnyMotion.animation(TawnyMotion.hover, reduceMotion: reduceMotion), value: isOpen)
                    .accessibilityHidden(true)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, TawnySpace.s6)
            .frame(height: 20)
            .background(fill, in: RoundedRectangle(cornerRadius: TawnyRadius.sm, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: TawnyRadius.sm, style: .continuous)
                    .strokeBorder(border, lineWidth: 0.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: TawnyRadius.sm, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!active)
        .tawnyFocusRing((isFocused && !focusedByPointer) || forced == .focus, cornerRadius: TawnyRadius.sm, inset: 0)
        .focused($isFocused)
        .focusEffectDisabled()
        .onChange(of: isFocused) { _, focused in
            if !focused {
                focusedByPointer = false
            }
        }
        .trackingHover($isHovered)
        .help(disabledReason ?? (isOpen ? String(localized: "Close branch switcher") : String(localized: "Switch branch (⌘B)")))
        .accessibilityLabel(isDetached ? title : String(localized: "Branch \(String(describing: title))"))
        .accessibilityHint(disabledReason ?? (isOpen ? String(localized: "Closes the branch switcher") : String(localized: "Opens the branch switcher")))
        .accessibilityIdentifier("branch-button")
    }

    private var foreground: Color {
        if !active {
            return TawnyColor.disabled
        }
        if isOpen {
            return TawnyColor.accentText
        }
        return hovered ? TawnyColor.textPrimary : TawnyColor.textSecondary
    }

    private var iconColor: Color {
        if !active {
            return TawnyColor.disabled
        }
        if isOpen {
            return TawnyColor.accentText
        }
        return isDetached ? TawnyColor.warning : TawnyColor.textSecondary
    }

    private var fill: Color {
        if isOpen {
            return TawnyColor.accentFill
        }
        if hovered {
            return TawnyColor.fillHover
        }
        return TawnyColor.surface.opacity(0.65)
    }

    private var border: Color {
        if isOpen {
            return TawnyColor.accent.opacity(0.35)
        }
        return active ? TawnyColor.controlBorder : TawnyColor.separator
    }
}

/// One branch item inside the branch switcher list (Phase 14).
public struct BranchRow: View {
    let model: BranchRowModel
    let onSelect: () -> Void
    /// "Merge “x” into main…" (Phase 22): the context menu, ⌥-click and ⌥↩. `nil` for the current branch.
    let merge: (title: String, action: () -> Void)?

    @Environment(\.tawnyForcedInteraction) private var forced
    @FocusState private var isFocused: Bool
    @State private var isHovered = false
    @State private var focusedByPointer = false

    public init(
        _ model: BranchRowModel,
        merge: (title: String, action: () -> Void)? = nil,
        onSelect: @escaping () -> Void = {}
    ) {
        self.model = model
        self.merge = merge
        self.onSelect = onSelect
    }

    public var body: some View {
        HStack(spacing: TawnySpace.s6) {
            Image(systemName: iconName)
                .font(.system(size: 10.5, weight: model.isCurrent ? .semibold : .regular))
                .foregroundStyle(iconColor)
                .frame(width: 14)
                .accessibilityHidden(true)
            Text(model.name)
                .font(TawnyType.path.font)
                .foregroundStyle(TawnyColor.textPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
            if model.isCurrent {
                Text("current")
                    .font(TawnyType.label.font)
                    .foregroundStyle(TawnyColor.accentText)
                    .fixedSize()
            } else if model.isRemote {
                Text("remote")
                    .font(TawnyType.meta.font)
                    .foregroundStyle(TawnyColor.textSecondary)
                    .padding(.horizontal, TawnySpace.s4)
                    .overlay(Capsule().strokeBorder(TawnyColor.separator, lineWidth: 0.5))
                    .fixedSize()
            }
            Spacer(minLength: TawnySpace.s6)
            if !model.age.isEmpty {
                Text(model.age)
                    .font(TawnyType.meta.font.monospacedDigit())
                    .foregroundStyle(TawnyColor.textSecondary)
            }
        }
        .padding(.horizontal, TawnySpace.s8)
        .frame(height: TawnySize.fileRowHeight)
        .background(rowFill, in: RoundedRectangle(cornerRadius: TawnyRadius.sm, style: .continuous))
        .overlay(alignment: .leading) {
            if model.isCurrent {
                Capsule()
                    .fill(TawnyColor.accent)
                    .frame(width: 2.5)
                    .padding(.vertical, TawnySpace.s4)
            }
        }
        .tawnyFocusRing((isFocused && !focusedByPointer) || forced == .focus, cornerRadius: TawnyRadius.sm, inset: 0)
        .contentShape(Rectangle())
        .onTapGesture {
            focusedByPointer = true
            isFocused = true
            if let merge, NSEvent.modifierFlags.contains(.option) {
                merge.action()
            } else {
                onSelect()
            }
        }
        .onChange(of: isFocused) { _, focused in
            if !focused {
                focusedByPointer = false
            }
        }
        .trackingHover($isHovered)
        .help(merge.map { "\(model.tooltip)\n⌥-click: \($0.title)" } ?? model.tooltip)
        .contextMenu {
            if let merge {
                Button(merge.title, systemImage: "arrow.triangle.merge", action: merge.action)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.accessibilityLabel)
        .accessibilityAddTraits(model.isCurrent ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, onSelect)
        .modifier(MergeAccessibilityAction(merge: merge))
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(.return, phases: .down) { press in
            if let merge, press.modifiers.contains(.option) {
                merge.action()
            } else {
                onSelect()
            }
            return .handled
        }
        .onKeyPress(.space) { onSelect(); return .handled }
    }

    /// VoiceOver's actions menu offers the merge too.
    private struct MergeAccessibilityAction: ViewModifier {
        let merge: (title: String, action: () -> Void)?

        func body(content: Content) -> some View {
            if let merge {
                content.accessibilityAction(named: Text(merge.title), merge.action)
            } else {
                content
            }
        }
    }

    private var iconName: String {
        if model.isCurrent {
            return "checkmark"
        }
        return model.isRemote ? "cloud" : "arrow.branch"
    }

    private var iconColor: Color {
        if model.isCurrent {
            return TawnyColor.accentText
        }
        return model.isRemote ? TawnyColor.info : TawnyColor.textSecondary
    }

    private var rowFill: Color {
        if model.isCurrent {
            return TawnyColor.accentFill
        }
        return isHovered || forced == .hover ? TawnyColor.fillHover : .clear
    }
}
