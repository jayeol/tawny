import SwiftUI
import TawnyCore
import TawnyDesign

struct MergeRequestList: View {
    let model: PopoverModel

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let inbox = model.pullRequests, inbox.enabledAccounts.contains(where: { $0.kind == .gitlab }) {
                let query = model.searchText.trimmingCharacters(in: .whitespacesAndNewlines)
                let rows = inbox.mergeRequests.filter { $0.matches(query) }
                HStack {
                    Text(String(localized: "Open merge requests")).fontWeight(.semibold)
                    Spacer()
                    if inbox.isListing || inbox.listedAt == nil {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(String(localized: "\(Set(inbox.projects.values).count) GitLab projects"))
                    }
                }
                .font(.caption)
                .foregroundStyle(TawnyColor.textSecondary)
                if !inbox.failedProjects.isEmpty {
                    Label(String(localized: "Incomplete results. Could not read: ") + inbox.failedProjects.joined(separator: ", "),
                          systemImage: "exclamationmark.triangle")
                        .foregroundStyle(TawnyColor.warning)
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if rows.isEmpty, inbox.failedProjects.isEmpty {
                    if inbox.listedAt == nil || inbox.isListing {
                        notice("arrow.triangle.2.circlepath", String(localized: "Checking GitLab projects…"))
                    } else if inbox.projects.isEmpty {
                        notice("folder", String(localized: "No repositories match your GitLab accounts."))
                    } else if !query.isEmpty {
                        notice("magnifyingglass", String(localized: "No matching merge requests"))
                    } else {
                        notice("checkmark.circle", String(localized: "No open merge requests"))
                    }
                }
                ForEach(rows) { row in
                    MergeRequestCard(row: row) { model.launcher.openURL(row.url) }
                }
            } else {
                notice("person.crop.circle", String(localized: "Enable GitLab in Settings → Accounts."))
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .accessibilityIdentifier("mr-list")
    }

    private func notice(_ icon: String, _ text: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.title2).foregroundStyle(TawnyColor.accentText)
            Text(text).foregroundStyle(TawnyColor.textSecondary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 18)
    }
}

private struct MergeRequestCard: View {
    let row: OpenMergeRequest
    let open: () -> Void
    @State private var hovered = false

    private var status: (String, TawnyTone) {
        switch row.status {
        case .conflict: (String(localized: "Merge conflicts"), .danger)
        case .failed: (String(localized: "Pipeline failed"), .danger)
        case .draft: (String(localized: "Draft"), .neutral)
        case .running: (String(localized: "Pipeline running"), .info)
        case .review: (String(localized: "Review required"), .warning)
        case .open: (String(localized: "Awaiting merge"), .success)
        case .unknown: (String(localized: "Status unavailable"), .neutral)
        }
    }

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(row.project.path.split(separator: "/").last.map(String.init) ?? row.project.path)
                        .lineLimit(1).truncationMode(.middle).fontWeight(.semibold)
                    Spacer(minLength: 4)
                    StatusPill(status.0, tone: status.1).fixedSize()
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("!\(row.number)").foregroundStyle(TawnyColor.accentText).monospacedDigit()
                    Text(verbatim: row.title).lineLimit(2).multilineTextAlignment(.leading)
                }
                HStack(spacing: 5) {
                    Image(systemName: "arrow.triangle.merge")
                    Text(verbatim: row.source).truncationMode(.middle)
                    Text("→")
                    Text(verbatim: row.target).truncationMode(.middle)
                    Spacer(minLength: 0)
                }
                .font(.system(size: 11, design: .monospaced))
                HStack {
                    Text(verbatim: "@" + row.author)
                    Spacer()
                    Text(row.updated.formatted(.relative(presentation: .numeric)))
                    Image(systemName: "arrow.up.right")
                }
                .foregroundStyle(TawnyColor.textSecondary)
                .font(.caption)
            }
            .lineLimit(1)
            .foregroundStyle(TawnyColor.textPrimary)
            .padding(12)
            .background(hovered ? TawnyColor.fillHover : TawnyColor.surface, in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help("\(row.project.host)/\(row.project.path) · !\(row.number)\n\(row.title)\n\(row.source) → \(row.target)")
        .accessibilityIdentifier("mr-\(row.id)")
    }
}
