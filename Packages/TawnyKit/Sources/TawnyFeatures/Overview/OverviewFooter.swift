import SwiftUI
import TawnyCore
import TawnyDesign

/// The 30 px status line (R6): progress, a brief success message, or when Tawny last updated,
/// with the repository count on the right.
struct OverviewFooter: View {
    let model: PopoverModel

    var body: some View {
        HStack(spacing: TawnySpace.s6) {
            leading
            Spacer(minLength: TawnySpace.s8)
            // The count is in the header; the footer's right side says when Tawny fetches next.
            if showsStatus, let store = model.store {
                Text(OverviewPresentation.autoFetchText(store))
                    .fixedSize()
            }
        }
        .font(.system(size: 11.5))
        .foregroundStyle(TawnyColor.textSecondary)
        .lineLimit(1)
        .padding(.horizontal, TawnySpace.s16)
        .frame(height: 30)
        // One element that reads both sides, e.g. "Updated just now · Auto-fetch every 15 min, 9 repositories".
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityIdentifier("footer")
    }

    private var accessibilityText: String {
        let count = OverviewPresentation.countLabel(model.items.count, "repository", plural: "repositories")
        var leading = ""
        if model.isLoading {
            leading = String(localized: "Checking \(String(describing: count))…")
        } else if model.store?.isRefreshingAll == true {
            leading = String(localized: "Refreshing…")
        } else if let message = model.footerMessage {
            leading = message.text
        } else if let store = model.store {
            leading = statusLine(store, now: .now)
        }
        return model.hasRepositories ? "\(leading), \(count)" : leading
    }

    @ViewBuilder private var leading: some View {
        if model.isLoading {
            TawnySpinner()
            Text(String(localized: "Checking \(String(describing: OverviewPresentation.countLabel(model.items.count, "repository", plural: "repositories")))…"))
        } else if model.store?.isRefreshingAll == true {
            TawnySpinner(.fetch) // Refresh all re-reads statuses, then fetches
            Text(String(localized: "Refreshing…"))
        } else if let message = model.footerMessage {
            if message.isSuccess {
                Image(systemName: "checkmark.circle")
                    .foregroundStyle(TawnyColor.success)
                    .accessibilityHidden(true)
            }
            Text(message.text)
                .foregroundStyle(TawnyColor.textPrimary)
                .truncationMode(.tail)
                .help(message.text)
        } else if let store = model.store {
            Circle()
                .fill(model.items.contains { model.problem(for: $0) != nil } ? TawnyColor.warning : TawnyColor.success)
                .frame(width: 7, height: 7)
                .accessibilityHidden(true)
            // Re-evaluated every 30 s so "2 min ago" stays true while the popover is open.
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Text(updatedLine(store, now: context.date))
            }
        }
    }

    /// The plain status (not loading, refreshing or a message), which has the auto-fetch interval on the right.
    private var showsStatus: Bool {
        !model.isLoading && model.store?.isRefreshingAll != true && model.footerMessage == nil
    }

    private func updatedLine(_ store: RepositoryStore, now: Date) -> String {
        let lastUpdate = model.showsMergeRequests ? model.pullRequests?.listedAt : store.items.compactMap(\.snapshot.lastRefreshed).max()
        return OverviewPresentation.updatedText(lastUpdate, now: now).map { String(localized: "Updated \(String(describing: $0))") } ?? ""
    }

    private func statusLine(_ store: RepositoryStore, now: Date) -> String {
        let autoFetch = OverviewPresentation.autoFetchText(store)
        let lastUpdate = model.showsMergeRequests ? model.pullRequests?.listedAt : store.items.compactMap(\.snapshot.lastRefreshed).max()
        guard let updated = OverviewPresentation.updatedText(lastUpdate, now: now) else { return autoFetch }
        return String(localized: "Updated \(String(describing: updated)) · \(String(describing: autoFetch))")
    }
}
