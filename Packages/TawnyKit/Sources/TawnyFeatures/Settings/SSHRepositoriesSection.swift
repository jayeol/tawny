import SwiftUI
import TawnyCore
import TawnyDesign
import TawnyGit

/// Step 3's list: the repositories on an account's host that still push and pull over HTTPS, a line
/// each with Use SSH…, then Use SSH for All…. The full old and new URLs are in each line's tooltip
/// and the confirmation. The new URL is checked with `git ls-remote` before it's kept; if that fails
/// the old one is put back. A switched repository leaves the list (the step then counts it).
struct SSHRepositoriesSection: View {
    let account: ForgeAccount
    let repositories: RepositoryStore
    let items: [RepoItem]

    @State private var confirming: [RepoItem] = []
    @State private var switching: Set<UUID> = []
    @State private var problems: [UUID: String] = [:]

    var body: some View {
        VStack(alignment: .leading, spacing: TawnySpace.s4) {
            ForEach(items) { item in
                row(item)
            }
            if items.count > 1 {
                HStack {
                    Spacer(minLength: 0)
                    Button(String(localized: "Use SSH for All…")) { confirming = items }
                        .disabled(!switching.isEmpty)
                        .accessibilityIdentifier("ssh-switch-all-\(account.host)")
                }
            }
        }
        .padding(.top, TawnySpace.s2)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ssh-repositories-\(account.host)")
        .confirmationDialog(
            confirmationTitle,
            isPresented: Binding(get: { !confirming.isEmpty }, set: {
                if !$0 {
                    confirming = []
                }
            })
        ) {
            Button(confirming.count == 1 ? String(localized: "Use SSH") : String(localized: "Use SSH for \(String(describing: confirming.count)) Repositories")) {
                let items = confirming
                Task { await switchToSSH(items) }
            }
            Button(String(localized: "Cancel"), role: .cancel) {}
        } message: {
            Text(confirmationMessage)
        }
    }

    private func row(_ item: RepoItem) -> some View {
        let remote = repositories.trackedRemotes[item.id]
        let name = item.repository.displayName
        let scheme = remote?.url.lowercased().hasPrefix("http://") == true ? "HTTP" : "HTTPS"
        return VStack(alignment: .leading, spacing: TawnySpace.s2) {
            HStack(spacing: TawnySpace.s8) {
                Image(systemName: "folder")
                    .foregroundStyle(TawnyColor.textSecondary)
                    .accessibilityHidden(true)
                Text(name)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Text("\(scheme) → SSH")
                    .font(.caption)
                    .foregroundStyle(TawnyColor.textSecondary)
                Spacer(minLength: 0)
                if switching.contains(item.id) {
                    ProgressView().controlSize(.small)
                    Text(String(localized: "Checking…"))
                        .font(.callout)
                        .foregroundStyle(TawnyColor.textSecondary)
                } else {
                    Button(String(localized: "Use SSH…")) { confirming = [item] }
                        .controlSize(.small)
                        .disabled(!switching.isEmpty)
                        .accessibilityIdentifier("ssh-switch-\(name)")
                }
            }
            .help(remote.flatMap { remote in remote.sshURL.map { "\(remote.name): \(remote.url) → \($0)" } } ?? "")
            if let problem = problems[item.id] {
                Label(problem, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(TawnyColor.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("ssh-switch-problem-\(name)")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "\(String(describing: name)), uses \(scheme)"))
    }

    private var confirmationTitle: String {
        confirming.count == 1
            ? String(localized: "Use SSH for \(String(describing: confirming[0].repository.displayName))?")
            : String(localized: "Use SSH for \(String(describing: confirming.count)) repositories?")
    }

    private var confirmationMessage: String {
        let what = if confirming.count == 1, let remote = repositories.trackedRemotes[confirming[0].id], let ssh = remote.sshURL {
            String(localized: "\(String(describing: remote.name)) changes from \(String(describing: remote.url)) to \(String(describing: ssh)).")
        } else {
            String(localized: "Each one’s remote changes to SSH: ")
                + confirming.map(\.repository.displayName).joined(separator: ", ") + "."
        }
        return what + String(localized: " Tawny checks the new URL with git ls-remote first and puts the old one back if it doesn’t work.")
    }

    private func switchToSSH(_ items: [RepoItem]) async {
        for item in items {
            switching.insert(item.id)
            problems[item.id] = nil
            do {
                try await repositories.switchRemoteToSSH(item.id)
            } catch {
                problems[item.id] = String(localized: "Remote unchanged. ") + ErrorCopy.message(error, action: nil)
            }
            switching.remove(item.id)
        }
    }
}
