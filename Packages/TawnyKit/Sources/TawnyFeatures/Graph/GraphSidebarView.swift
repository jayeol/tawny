import SwiftUI
import TawnyDesign
import TawnyGit

/// Left pane of the full graph window: checkboxes for local branches, remote branches grouped by remote, and tags.
struct GraphSidebarView: View {
    let model: GraphModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(String(localized: "Refs"))
                    .font(TawnyType.section.font)
                    .foregroundStyle(TawnyColor.textSecondary)
                Spacer()
                if !model.isShowingAllRefs {
                    TawnyButton(String(localized: "Show All"), kind: .plain, size: .small) {
                        model.showAllRefs()
                    }
                    .accessibilityIdentifier("graph-show-all-refs")
                }
            }
            .padding(.horizontal, TawnySpace.s12)
            .padding(.vertical, TawnySpace.s8)

            Rectangle()
                .fill(TawnyColor.separator)
                .frame(height: 0.5)

            ScrollView {
                VStack(alignment: .leading, spacing: TawnySpace.s12) {
                    if !model.localBranches.isEmpty {
                        refSection(title: String(localized: "Branches"), refs: model.localBranches)
                    }
                    ForEach(model.remoteGroups, id: \.remote) { group in
                        refSection(title: group.remote, refs: group.refs)
                    }
                    if !model.tags.isEmpty {
                        refSection(title: String(localized: "Tags"), refs: model.tags)
                    }
                    if model.graphRefs.refs.isEmpty, !model.isLoading {
                        Text(String(localized: "No branches or tags yet."))
                            .font(TawnyType.meta.font)
                            .foregroundStyle(TawnyColor.textSecondary)
                            .padding(.horizontal, TawnySpace.s12)
                            .padding(.top, TawnySpace.s8)
                    }
                }
                .padding(.vertical, TawnySpace.s8)
            }
        }
        .frame(minWidth: 160, idealWidth: 200, maxWidth: 300, maxHeight: .infinity)
        .background(TawnyColor.surface)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("graph-sidebar")
    }

    private func refSection(title: String, refs: [GraphRef]) -> some View {
        VStack(alignment: .leading, spacing: TawnySpace.s2) {
            Text(title)
                .font(TawnyType.section.font)
                .foregroundStyle(TawnyColor.textSecondary)
                .padding(.horizontal, TawnySpace.s12)
                .padding(.bottom, TawnySpace.s2)

            ForEach(refs) { ref in
                GraphSidebarRefRow(
                    ref: ref,
                    isChecked: model.isRefVisible(ref.fullName),
                    mergeTitle: model.mergeMenuTitle(for: ref),
                    onToggle: { model.toggleRef(ref.fullName) },
                    onShowOnly: { model.showOnlyRef(ref.fullName) },
                    onMerge: { model.openMerge(ref) }
                )
            }
        }
    }
}

private struct GraphSidebarRefRow: View {
    let ref: GraphRef
    let isChecked: Bool
    let mergeTitle: String?
    let onToggle: () -> Void
    let onShowOnly: () -> Void
    let onMerge: () -> Void
    @State private var isHovered = false

    private var displayName: String {
        switch ref.kind {
        case .localBranch, .tag:
            ref.name
        case let .remoteBranch(_, shortName):
            shortName
        }
    }

    var body: some View {
        HStack(spacing: TawnySpace.s6) {
            Toggle(isOn: Binding(get: { isChecked }, set: { _ in onToggle() })) {
                Text(displayName)
            }
            .toggleStyle(TawnyCheckboxStyle())
            .frame(width: 16)
            .accessibilityLabel("\(displayName), \(isChecked ? "shown" : "hidden")")
            .accessibilityIdentifier("graph-ref-\(ref.fullName)")
            Button(action: onToggle) {
                HStack(spacing: TawnySpace.s6) {
                    Text(displayName)
                        .font(ref.isHead ? TawnyType.path.font.weight(.semibold) : TawnyType.path.font)
                        .foregroundStyle(isChecked ? TawnyColor.textPrimary : TawnyColor.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if ref.isHead {
                        Text("HEAD")
                            .font(TawnyType.mono.font)
                            .foregroundStyle(TawnyColor.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // The checkbox is the control VoiceOver uses; the name is a bigger target for the pointer.
            .accessibilityHidden(true)
        }
        .padding(.horizontal, TawnySpace.s12)
        .padding(.vertical, TawnySpace.s4)
        .background(isHovered ? TawnyColor.fillHover : Color.clear)
        .onHover { isHovered = $0 }
        .contextMenu {
            Button(String(localized: "Show Only \(String(describing: displayName))")) { onShowOnly() }
            if let mergeTitle {
                Divider()
                Button(mergeTitle, systemImage: "arrow.triangle.merge") { onMerge() }
            }
        }
    }
}
