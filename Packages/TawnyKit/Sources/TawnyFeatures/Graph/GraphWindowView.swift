import SwiftUI
import TawnyCore
import TawnyDesign

/// Root view of the full graph window: toolbar + 3-pane split (sidebar, graph list, commit detail).
public struct GraphWindowView: View {
    @Bindable var model: GraphModel
    let store: RepositoryStore
    let settings: AppSettings?
    @FocusState private var isSearchFocused: Bool

    public init(model: GraphModel, store: RepositoryStore, settings: AppSettings? = nil) {
        self.model = model
        self.store = store
        self.settings = settings
    }

    private var currentSnapshot: RepoSnapshot? {
        store.items.first { $0.id == model.repositoryID }?.snapshot
    }

    public var body: some View {
        VStack(spacing: 0) {
            topBar
            Rectangle()
                .fill(TawnyColor.separator)
                .frame(height: 0.5)
            HSplitView {
                if model.isSidebarVisible {
                    GraphSidebarView(model: model)
                }
                GraphListView(model: model)
                GraphDetailPane(model: model, settings: settings)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(TawnyColor.background)
        .sheet(isPresented: Binding(get: { model.mergeSheet != nil }, set: {
            if !$0 {
                model.closeMerge()
            }
        })) {
            if let sheet = model.mergeSheet {
                GraphMergeSheet(model: model, sheet: sheet)
            }
        }
        .onChange(of: currentSnapshot) { _, newValue in
            if let newValue {
                model.snapshotDidChange(newValue)
            }
        }
        .onChange(of: model.searchFocusRequests) { _, _ in
            isSearchFocused = true
        }
        .onKeyPress(.upArrow) {
            guard !isSearchFocused else { return .ignored }
            model.selectPreviousCommit()
            return .handled
        }
        .onKeyPress(.downArrow) {
            guard !isSearchFocused else { return .ignored }
            model.selectNextCommit()
            return .handled
        }
        .onKeyPress(.escape) {
            if model.openFile != nil {
                model.closeCommitFile()
                return .handled
            }
            if !model.searchQuery.isEmpty {
                model.clearSearch()
                isSearchFocused = false
                return .handled
            }
            if isSearchFocused {
                isSearchFocused = false
                return .handled
            }
            return .ignored
        }
        .background {
            // Hidden keyboard shortcut buttons for ⌘F, ⌘G, ⇧⌘G, ⌘R.
            Group {
                Button("") { model.focusSearch() }
                    .keyboardShortcut("f", modifiers: .command)
                Button("") { Task { await model.nextMatch() } }
                    .keyboardShortcut("g", modifiers: .command)
                Button("") { Task { await model.previousMatch() } }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
                Button("") { Task { await model.refresh() } }
                    .keyboardShortcut("r", modifiers: .command)
            }
            .opacity(0)
            .frame(width: 0, height: 0)
            .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("graph-window-root")
    }

    private var topBar: some View {
        HStack(spacing: TawnySpace.s10) {
            Button {
                model.isSidebarVisible.toggle()
            } label: {
                Image(systemName: "sidebar.leading")
                    .font(.system(size: 13))
                    .foregroundStyle(TawnyColor.textSecondary)
            }
            .buttonStyle(.plain)
            .help(model.isSidebarVisible ? String(localized: "Hide Refs Sidebar") : String(localized: "Show Refs Sidebar"))
            .accessibilityLabel(model.isSidebarVisible ? String(localized: "Hide Refs Sidebar") : String(localized: "Show Refs Sidebar"))
            .accessibilityIdentifier("graph-toggle-sidebar")

            Text(model.repositoryName)
                .font(TawnyType.repoName.font)
                .foregroundStyle(TawnyColor.textPrimary)
                .lineLimit(1)

            if let status = model.statusMessage {
                Text(status)
                    .font(TawnyType.meta.font)
                    .foregroundStyle(TawnyColor.textSecondary)
                    .transition(.opacity)
            }

            Spacer(minLength: TawnySpace.s12)

            searchField

            if !model.searchMatches.isEmpty, let index = model.currentMatchIndex {
                HStack(spacing: TawnySpace.s4) {
                    Text(String(localized: "\(String(describing: index + 1)) of \(String(describing: model.searchMatches.count))"))
                        .font(TawnyType.meta.font)
                        .foregroundStyle(TawnyColor.textSecondary)
                        .monospacedDigit()
                        .accessibilityIdentifier("graph-search-count")
                    Button {
                        Task { await model.previousMatch() }
                    } label: {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .help(String(localized: "Previous Match (⇧⌘G)"))
                    .accessibilityLabel(String(localized: "Previous Match"))
                    .accessibilityIdentifier("graph-search-prev")

                    Button {
                        Task { await model.nextMatch() }
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .help(String(localized: "Next Match (⌘G)"))
                    .accessibilityLabel(String(localized: "Next Match"))
                    .accessibilityIdentifier("graph-search-next")
                }
            } else if !model.searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !model.isSearching {
                Text(String(localized: "No matches"))
                    .font(TawnyType.meta.font)
                    .foregroundStyle(TawnyColor.textSecondary)
                    .accessibilityIdentifier("graph-search-empty")
            }

            Button {
                Task { await model.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(TawnyColor.textSecondary)
            }
            .buttonStyle(.plain)
            .help(String(localized: "Refresh (⌘R)"))
            .accessibilityLabel(String(localized: "Refresh Graph"))
            .accessibilityIdentifier("graph-refresh")
        }
        .padding(.horizontal, TawnySpace.s12)
        .frame(height: 40)
        .background(TawnyColor.background)
    }

    private var searchField: some View {
        HStack(spacing: TawnySpace.s6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11))
                .foregroundStyle(TawnyColor.textTertiary)
                .accessibilityHidden(true)
            TextField(String(localized: "Search message, author or hash…"), text: $model.searchQuery)
                .textFieldStyle(.plain)
                .font(TawnyType.input.font)
                .focused($isSearchFocused)
                .onSubmit {
                    if model.searchMatches.isEmpty {
                        Task { await model.performSearch() }
                    } else {
                        Task { await model.nextMatch() }
                    }
                }
                .onChange(of: model.searchQuery) { _, newValue in
                    if newValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        model.clearSearch()
                    } else {
                        Task { await model.performSearch() }
                    }
                }
                .accessibilityIdentifier("graph-search-field")

            if model.isSearching {
                ProgressView().controlSize(.mini)
            } else if !model.searchQuery.isEmpty {
                Button {
                    model.clearSearch()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(TawnyColor.textTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(String(localized: "Clear Search"))
                .accessibilityIdentifier("graph-search-clear")
            }
        }
        .padding(.horizontal, TawnySpace.s8)
        .frame(width: 240, height: 26)
        .background(TawnyColor.surface, in: RoundedRectangle(cornerRadius: TawnyRadius.sm, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: TawnyRadius.sm, style: .continuous)
                .strokeBorder(isSearchFocused ? Color.clear : TawnyColor.controlBorder, lineWidth: 0.5)
        )
        .tawnyFocusRing(isSearchFocused, cornerRadius: TawnyRadius.sm, inset: 0)
    }
}
