import SwiftUI

/// One incoming commit row's display data (Phase 13), plain text so `TawnyDesign` stays independent of `TawnyGit`.
public struct IncomingCommitModel: Identifiable, Equatable, Sendable {
    public let hash: String
    public let shortHash: String
    public let subject: String
    public let authorName: String
    public let age: String
    public let tooltip: String
    public let accessibilityLabel: String

    public var id: String {
        hash
    }

    public init(
        hash: String,
        shortHash: String,
        subject: String,
        authorName: String,
        age: String,
        tooltip: String = "",
        accessibilityLabel: String = ""
    ) {
        self.hash = hash
        self.shortHash = shortHash
        self.subject = subject
        self.authorName = authorName
        self.age = age
        self.tooltip = tooltip.isEmpty ? "\(subject)\n\(shortHash) · \(authorName)" : tooltip
        self.accessibilityLabel = accessibilityLabel
            .isEmpty ? String(localized: "\(String(describing: subject)), by \(String(describing: authorName)), \(String(describing: age)), incoming") : accessibilityLabel
    }
}

/// One commit on `@{upstream}` that hasn't been pulled yet (Phase 13).
///
/// Uses a hollow `info` ring (in its lane when History shows the graph) and an optional `"Incoming"` label so colour is never the
/// only cue.
/// Clicking or pressing Space / Return opens its detail in the side panel.
public struct IncomingCommitRow: View {
    /// Alpha applied to `infoFill` on incoming commit containers so `text-secondary` keeps ≥ 4.5:1 on Dark glass.
    public static let containerTintOpacity: Double = 0.6

    let model: IncomingCommitModel
    let isSelected: Bool
    let showsTag: Bool
    let lane: GraphLane.Placement?
    let onSelect: () -> Void
    let onCopyHash: () -> Void

    @Environment(\.tawnyForcedInteraction) private var forced
    @FocusState private var isFocused: Bool
    @State private var isHovered = false
    @State private var focusedByPointer = false

    public init(
        _ model: IncomingCommitModel,
        isSelected: Bool = false,
        showsTag: Bool = true,
        lane: GraphLane.Placement? = nil,
        onSelect: @escaping () -> Void = {},
        onCopyHash: @escaping () -> Void = {}
    ) {
        self.model = model
        self.isSelected = isSelected
        self.showsTag = showsTag
        self.lane = lane
        self.onSelect = onSelect
        self.onCopyHash = onCopyHash
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: TawnySpace.s8) {
            Group {
                if let lane {
                    GraphLaneNode(id: model.hash, placement: lane, style: .incoming)
                } else {
                    CommitDot(.incoming)
                }
            }
            .alignmentGuide(.firstTextBaseline) { $0[.bottom] - 0.5 }
            VStack(alignment: .leading, spacing: 1) {
                Text(model.subject)
                    .font(TawnyType.body.font)
                    .foregroundStyle(TawnyColor.textPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                HStack(spacing: TawnySpace.s4) {
                    Text(model.authorName)
                        .lineLimit(1)
                    Text("·").accessibilityHidden(true)
                    Text(model.shortHash)
                        .font(TawnyType.mono.font)
                        .layoutPriority(1)
                    if showsTag {
                        Text(String(localized: "Incoming"))
                            .font(TawnyType.label.font)
                            .foregroundStyle(TawnyColor.info)
                            .layoutPriority(1)
                    }
                }
                .font(TawnyType.meta.font)
                .foregroundStyle(TawnyColor.textSecondary)
            }
            Spacer(minLength: TawnySpace.s6)
            Text(model.age)
                .font(TawnyType.meta.font.monospacedDigit())
                .foregroundStyle(TawnyColor.textSecondary)
        }
        .padding(.horizontal, TawnySpace.s6)
        .padding(.vertical, TawnySpace.s4)
        .background(background, in: RoundedRectangle(cornerRadius: TawnyRadius.xs))
        .overlay(alignment: .leading) {
            if isSelected {
                Capsule().fill(TawnyColor.accent).frame(width: 2.5).padding(.vertical, TawnySpace.s4)
            }
        }
        .tawnyFocusRing((isFocused && !focusedByPointer) || forced == .focus, cornerRadius: TawnyRadius.xs, inset: 0)
        .contentShape(Rectangle())
        .onTapGesture {
            focusedByPointer = true
            isFocused = true
            onSelect()
        }
        .onChange(of: isFocused) { _, focused in
            if !focused {
                focusedByPointer = false
            }
        }
        .trackingHover($isHovered)
        .help(model.tooltip)
        .contextMenu {
            Button(isSelected ? String(localized: "Hide Details") : String(localized: "Show Details"), systemImage: "sidebar.right", action: onSelect)
            Button(String(localized: "Copy Commit Hash"), systemImage: "doc.on.doc", action: onCopyHash)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.accessibilityLabel)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, onSelect)
        .accessibilityAction(named: isSelected ? String(localized: "Hide Details") : String(localized: "Show Details"), onSelect)
        .accessibilityAction(named: String(localized: "Copy Commit Hash"), onCopyHash)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.space, .return]) { _ in
            onSelect()
            return .handled
        }
    }

    private var background: Color {
        if isSelected {
            return TawnyColor.accentFill
        }
        if isHovered || forced == .hover {
            return TawnyColor.fillHover
        }
        return .clear
    }
}

/// The Changes tab's `"↓ 3 incoming"` disclosure bar above Pull (Phase 13), folded by default.
/// Shows what Pull will do (`"Pull will merge"` / `"Pull will rebase"`) when the branch is also ahead.
public struct IncomingDisclosureHeader: View {
    let count: Int
    let isExpanded: Bool
    let pullNote: String?
    let pullNoteIsWarning: Bool
    let tooltip: String?
    let onToggle: () -> Void

    @Environment(\.tawnyForcedInteraction) private var forced
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isFocused: Bool
    @State private var isHovered = false
    @State private var focusedByPointer = false

    public init(
        count: Int,
        isExpanded: Bool,
        pullNote: String? = nil,
        pullNoteIsWarning: Bool = false,
        tooltip: String? = nil,
        onToggle: @escaping () -> Void = {}
    ) {
        self.count = count
        self.isExpanded = isExpanded
        self.pullNote = pullNote
        self.pullNoteIsWarning = pullNoteIsWarning
        self.tooltip = tooltip
        self.onToggle = onToggle
    }

    public var body: some View {
        HStack(spacing: TawnySpace.s6) {
            Image(systemName: "chevron.right")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(TawnyColor.textSecondary)
                .rotationEffect(.degrees(isExpanded ? 90 : 0))
                .animation(TawnyMotion.animation(TawnyMotion.hover, reduceMotion: reduceMotion), value: isExpanded)
                .frame(width: 10)
                .accessibilityHidden(true)
            HStack(spacing: TawnySpace.s4) {
                Image(systemName: "arrow.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(TawnyColor.info)
                Text(String(localized: "\(String(describing: count)) incoming"))
                    .font(TawnyType.meta.font.weight(.medium))
                    .monospacedDigit()
                    .foregroundStyle(TawnyColor.textPrimary)
            }
            Spacer(minLength: TawnySpace.s6)
            if let pullNote {
                Text(pullNote)
                    .font(TawnyType.meta.font)
                    .foregroundStyle(pullNoteIsWarning ? TawnyColor.warning : TawnyColor.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.horizontal, TawnySpace.s8)
        .frame(height: 26)
        .background(
            isHovered || forced == .hover ? TawnyColor.fillHover : .clear,
            in: RoundedRectangle(cornerRadius: TawnyRadius.sm)
        )
        .tawnyFocusRing((isFocused && !focusedByPointer) || forced == .focus, cornerRadius: TawnyRadius.sm, inset: 0)
        .contentShape(Rectangle())
        .onTapGesture {
            focusedByPointer = true
            isFocused = true
            onToggle()
        }
        .onChange(of: isFocused) { _, focused in
            if !focused {
                focusedByPointer = false
            }
        }
        .trackingHover($isHovered)
        .help(tooltip ?? (isExpanded ? String(localized: "Hide incoming commits") : String(localized: "Show incoming commits")))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isExpanded ? "expanded" : "collapsed")
        .accessibilityAction(.default, onToggle)
        .focusable()
        .focused($isFocused)
        .focusEffectDisabled()
        .onKeyPress(keys: [.space, .return]) { _ in
            onToggle()
            return .handled
        }
    }

    private var accessibilityLabel: String {
        let base = count == 1 ? String(localized: "1 incoming commit") : String(localized: "\(String(describing: count)) incoming commits")
        guard let pullNote else { return base }
        return "\(base), \(pullNote)"
    }
}
