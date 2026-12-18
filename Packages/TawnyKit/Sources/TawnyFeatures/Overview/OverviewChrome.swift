import SwiftUI
import TawnyCore
import TawnyDesign

/// Owl mark and title on the left; Refresh (⌘R) and Settings (⌘,) on the right (R12).
struct OverviewHeader: View {
    let model: PopoverModel

    private var isRefreshing: Bool {
        if model.showsMergeRequests { return model.pullRequests?.isListing == true }
        return model.store?.isRefreshingAll == true && !model.isLoading
    }

    var body: some View {
        HStack(spacing: TawnySpace.s10) {
            LiveOwl(activity: model.menuBarActivity, openCount: model.openCount, height: 26)
                .foregroundStyle(TawnyColor.textPrimary)
                .frame(width: 34, height: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("Tawny")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(TawnyColor.textPrimary)
                if model.hasRepositories {
                    summary
                        .font(.system(size: 12))
                        .foregroundStyle(TawnyColor.textSecondary)
                        .lineLimit(1)
                }
            }
            .accessibilityElement(children: .combine)
            Spacer()
            TawnyButton(
                systemImage: "arrow.clockwise",
                label: isRefreshing ? String(localized: "Refreshing") :
                    (model.showsMergeRequests ? String(localized: "Refresh merge requests") : String(localized: "Refresh all repositories")),
                isSpinning: isRefreshing,
                action: model.refresh
            )
            .frame(width: 30, height: 30)
            .tawnyGlass(cornerRadius: TawnyRadius.md)
            .help(String(localized: "Refresh (⌘R)"))
            .keyboardShortcut("r", modifiers: .command)
            .disabled(!model.hasRepositories || model.isLoading || isRefreshing)
            .accessibilityIdentifier("refresh-button")
            TawnyButton(systemImage: "gearshape", label: String(localized: "Settings"), action: model.openSettings)
                .frame(width: 30, height: 30)
                .tawnyGlass(cornerRadius: TawnyRadius.md)
                .help(String(localized: "Settings (⌘,)"))
                .keyboardShortcut(",", modifiers: .command)
                .accessibilityIdentifier("settings-button")
        }
        .padding(.horizontal, TawnySpace.s16)
        .padding(.top, TawnySpace.s16)
        .padding(.bottom, TawnySpace.s12)
    }

    /// "9 repositories · 3 need attention", the second part in the warning colour.
    private var summary: Text {
        let count = Text(OverviewPresentation.countLabel(model.items.count, "repository", plural: "repositories"))
        let attention = model.attentionCount
        guard !model.isLoading, attention > 0 else { return count }
        let needs = Text(String(localized: "count.needsAttention", defaultValue: "\(attention) need\(attention == 1 ? "s" : "") attention"))
            .fontWeight(.semibold)
            .foregroundColor(TawnyColor.warning)
        return Text("\(count) · \(needs)")
    }
}

/// Always visible above the chips (R3). ⌘F focuses it; Esc clears it, then leaves it.
struct SearchField: View {
    @Bindable var model: PopoverModel
    let focus: FocusState<PopoverFocus?>.Binding

    private var isFocused: Bool {
        focus.wrappedValue == .search
    }

    var body: some View {
        HStack(spacing: TawnySpace.s6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(TawnyColor.textSecondary)
                .accessibilityHidden(true)
            let prompt = model.showsMergeRequests ? String(localized: "Search merge requests") : String(localized: "Search repositories")
            TextField(
                prompt,
                text: $model.searchText,
                prompt: Text(prompt).foregroundStyle(TawnyColor.textTertiary)
            )
            .textFieldStyle(.plain)
            .font(TawnyType.input.font)
            .foregroundStyle(TawnyColor.textPrimary)
            .focused(focus, equals: .search)
            // The prompt isn't read as the field's name.
            .accessibilityLabel(prompt)
            .accessibilityIdentifier("search-field")
            .onKeyPress(.downArrow) {
                model.moveFocus(by: 1)
                return .handled
            }
            if !model.searchText.isEmpty {
                Button {
                    model.searchText = ""
                    focus.wrappedValue = .search
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundStyle(TawnyColor.surface)
                        .frame(width: 14, height: 14)
                        .background(TawnyColor.textTertiary, in: Circle())
                        .frame(width: 16, height: 16)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(String(localized: "Clear search"))
                .accessibilityLabel(String(localized: "Clear search"))
            } else if !isFocused {
                Text("⌘F")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(TawnyColor.textSecondary)
                    .padding(.horizontal, 6)
                    .frame(height: 18)
                    .background(TawnyColor.fillHover, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                    .accessibilityHidden(true)
            }
        }
        .padding(.leading, TawnySpace.s10)
        .padding(.trailing, TawnySpace.s8)
        .frame(height: 34)
        .tawnyGlass(cornerRadius: TawnyRadius.lg - 2)
        .tawnyFocusRing(isFocused, cornerRadius: TawnyRadius.lg - 2, inset: 0)
        .contentShape(Rectangle())
        .onTapGesture { focus.wrappedValue = .search }
    }
}

/// Repository filters and the GitLab MR inbox. Every chip but All shows a count (R4); counts are hidden
/// while the first statuses load, because they'd be wrong.
struct FilterBar: View {
    @Bindable var model: PopoverModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var requestCount: Int? {
        guard let requests = model.pullRequests, requests.listedAt != nil, requests.failedProjects.isEmpty else { return nil }
        return requests.mergeRequests.count
    }

    var body: some View {
        let counts = model.store?.counts ?? [:]
        HStack(spacing: 2) {
            ForEach(RepoFilter.allCases, id: \.self) { filter in
                FilterChip(
                    filter.title,
                    shortTitle: filter.shortTitle,
                    count: filter == .all || model.isLoading ? nil : counts[filter] ?? 0,
                    isSelected: !model.showsMergeRequests && model.filter == filter
                ) {
                    model.filter = filter
                }
            }
            FilterChip("MR", count: requestCount, isSelected: model.showsMergeRequests) {
                model.expandedID = nil
                model.showsMergeRequests = true
                model.refreshInbox()
            }
            .accessibilityIdentifier("filter-mr")
        }
        .onChange(of: Set(model.items.map(\.id))) { model.refreshInbox() }
        .padding(3)
        .tawnyGlass(cornerRadius: TawnyRadius.lg - 2)
        .animation(TawnyMotion.animation(TawnyMotion.hover, reduceMotion: reduceMotion), value: model.filter)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Filter repositories"))
    }
}

extension RepoFilter {
    var title: String {
        switch self {
        case .all: String(localized: "All")
        case .changed: String(localized: "Changed")
        case .needsPush: String(localized: "Needs push")
        case .needsPull: String(localized: "Needs pull")
        }
    }

    /// Five segments share the popover's width, so the longer titles are shortened on screen.
    var shortTitle: String? {
        switch self {
        case .needsPush: String(localized: "filter.push", defaultValue: "Push")
        case .needsPull: String(localized: "filter.pull", defaultValue: "Pull")
        default: nil
        }
    }
}
