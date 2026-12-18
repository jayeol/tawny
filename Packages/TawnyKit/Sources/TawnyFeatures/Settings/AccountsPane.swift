import AppKit
import SwiftUI
import TawnyCore
import TawnyDesign

/// Settings → Accounts (Phase 20), laid out like Repositories: the forge accounts (github.com,
/// gitlab.com, GitHub Enterprise, a self-hosted GitLab), each with its switch in its row and its
/// token, Test Connection, SSH and Remove Account… opening in place, then Add Account…. The list scrolls
/// inside a fixed height. Nothing is asked of a host until an account is added for it.
struct AccountsPane: View {
    @Bindable var settings: AppSettings
    let pullRequests: PullRequestStore?
    let repositories: RepositoryStore?

    @State private var expanded: UUID?
    @State private var isAdding = false
    @State private var addingHost = ""
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    static let listHeight: CGFloat = 300

    /// `expanded`: an account open from the start (snapshots).
    init(settings: AppSettings, pullRequests: PullRequestStore?, repositories: RepositoryStore? = nil, expanded: UUID? = nil) {
        self.settings = settings
        self.pullRequests = pullRequests
        self.repositories = repositories
        _expanded = State(initialValue: expanded)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TawnySpace.s10) {
            if let pullRequests {
                Group {
                    if settings.forgeAccounts.isEmpty {
                        Text(
                            String(localized: "No accounts yet. Add one to show pull request and merge request status for repositories on its host.")
                        )
                        .multilineTextAlignment(.center)
                        .foregroundStyle(TawnyColor.textSecondary)
                        .padding(TawnySpace.s16)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(.background, in: RoundedRectangle(cornerRadius: TawnyRadius.sm))
                        .overlay(RoundedRectangle(cornerRadius: TawnyRadius.sm).strokeBorder(.separator))
                        .accessibilityIdentifier("accounts-empty")
                    } else {
                        SettingsRowList(identifier: "settings-accounts", label: String(localized: "Accounts")) {
                            ForEach(settings.forgeAccounts) { account in
                                row(account, pullRequests)
                            }
                        }
                    }
                }
                .frame(height: Self.listHeight)

                HStack {
                    Button(String(localized: "Add Account…")) {
                        addingHost = ""
                        isAdding = true
                    }
                    .accessibilityIdentifier("add-account")
                    Spacer()
                }

                Text(String(localized: "settings.AccountsPane.help", defaultValue: """
                Click an account for its token, Test Connection and SSH. Tokens are kept in your Keychain; until Tawny is \
                signed with a Developer ID, macOS asks again after each update before Tawny can read them. Signing in \
                with gh or glab avoids that.
                """))
                .font(.callout)
                .foregroundStyle(TawnyColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(String(localized: "Pull request status needs Git. Choose a git in Git & Refresh first."))
                    .foregroundStyle(TawnyColor.textSecondary)
            }
        }
        .padding(20)
        .frame(width: 520)
        .sheet(isPresented: $isAdding) {
            AddAccountSheet(settings: settings, host: addingHost) { added in
                expanded = added.id
            }
        }
        // Each account's SSH, at once, so its closed row can say whether SSH works.
        .task(id: settings.forgeAccounts.map(\.id)) {
            guard let pullRequests else { return }
            await withTaskGroup(of: Void.self) { group in
                for account in settings.forgeAccounts where pullRequests.sshStatuses[account.id] == nil {
                    group.addTask { await pullRequests.checkSSH(account) }
                }
            }
        }
        // The popover's Set Up SSH… and Use SSH…: the host's account, or Add Account… for it.
        .onChange(of: pullRequests?.accountRequest, initial: true) { _, hostname in
            guard let hostname else { return }
            pullRequests?.accountRequest = nil
            if let account = settings.forgeAccounts.first(where: { $0.hostname == hostname }) {
                expanded = account.id
            } else {
                addingHost = hostname
                isAdding = true
            }
        }
    }

    private func row(_ account: ForgeAccount, _ pullRequests: PullRequestStore) -> some View {
        ExpandableRow(
            isExpanded: $expanded.isExpanded(account.id, reduceMotion: reduceMotion),
            identifier: "account-row-\(account.host)"
        ) {
            AccountLine(account: account, problem: pullRequests.hostErrors[account.id], ssh: pullRequests.sshStatuses[account.id])
        } accessory: {
            Toggle(String(localized: "Show \(String(describing: account.kind.requestNoun)) status for \(String(describing: account.title))"), isOn: Binding(
                get: { account.isEnabled },
                set: { isOn in settings.updateForgeAccount(account.id) { $0.isEnabled = isOn } }
            ))
            .labelsHidden()
            .toggleStyle(.switch)
            .controlSize(.small)
            .accessibilityIdentifier("pull-requests-toggle-\(account.host)")
        } detail: {
            AccountDetail(account: account, settings: settings, pullRequests: pullRequests, repositories: repositories) {
                expanded = nil
            }
            .id(account.id)
        }
    }
}

private struct AccountLine: View {
    let account: ForgeAccount
    let problem: ForgeError?
    let ssh: SSHStatus?

    var body: some View {
        HStack(spacing: TawnySpace.s8) {
            Image(systemName: "person.crop.circle")
                .foregroundStyle(TawnyColor.textSecondary)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(account.kind.name)
                    .fontWeight(.medium)
                Text(account.host)
                    .font(.caption)
                    .foregroundStyle(TawnyColor.textSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            status
        }
        .padding(.vertical, 2)
    }

    /// In words, never colour alone: pull request status, then SSH ("zachary.goh · SSH works").
    private var status: some View {
        let requests: String? = if !account.isEnabled {
            String(localized: "Off")
        } else if problem != nil {
            String(localized: "Needs attention")
        } else {
            account.login
        }
        let sshSummary = SSHSteps.summary(ssh)
        let needsAttention = (account.isEnabled && problem != nil) || (ssh != nil && ssh?.isAuthenticated != true)
        let words = [requests, sshSummary].compactMap(\.self).joined(separator: " · ")
        return HStack(spacing: TawnySpace.s4) {
            if needsAttention {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(TawnyColor.warning)
            }
            Text(words)
                .foregroundStyle(TawnyColor.textSecondary)
                .lineLimit(1)
        }
        .font(.caption)
        .accessibilityElement(children: .combine)
    }
}

/// An account's options, in its row: where its token comes from, Test Connection and Remove Account….
private struct AccountDetail: View {
    let account: ForgeAccount
    @Bindable var settings: AppSettings
    let pullRequests: PullRequestStore
    let repositories: RepositoryStore?
    let onRemove: () -> Void

    @State private var source: TokenSource?
    @State private var hasCheckedSource = false
    @State private var pasted = ""
    @State private var test: TestState = .idle
    @State private var saveError: String?
    @State private var isConfirmingRemoval = false

    enum TestState: Equatable {
        case idle, testing
        case connected(String)
        case failed(ForgeError)
    }

    private var kind: ForgeKind {
        account.kind
    }

    /// Stable across launches for UI tests: one account per host.
    private var key: String {
        account.host
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TawnySpace.s12) {
            VStack(alignment: .leading, spacing: TawnySpace.s6) {
                SettingsSectionHeading(kind == .github ? String(localized: "Pull request status") : String(localized: "Merge request status"))
                HStack(spacing: TawnySpace.s6) {
                    Text(String(localized: "Token:"))
                    Text(hasCheckedSource ? PullRequestPresentation.sourceDescription(source, kind: kind) : String(localized: "Checking…"))
                        .foregroundStyle(TawnyColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("token-source-\(key)")
                    Spacer(minLength: 0)
                    Button(String(localized: "Test Connection")) { runTest() }
                        .controlSize(.small)
                        .disabled(test == .testing || !hasCheckedSource || source == nil)
                        .accessibilityIdentifier("test-connection-\(key)")
                }
                if test != .idle {
                    HStack(spacing: TawnySpace.s6) { testResult }
                }
                tokenField
                if case let .failed(error) = test {
                    problem(error)
                } else if let error = pullRequests.hostErrors[account.id], account.isEnabled {
                    problem(error)
                }
                Text(footer)
                    .font(.callout)
                    .foregroundStyle(TawnyColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider()
            AccountSSHSection(account: account, pullRequests: pullRequests, hasToken: source != nil, repositories: repositories)

            Divider()
            HStack {
                Link(String(localized: "Create a token on \(String(describing: account.siteName))"), destination: account.newTokenURL)
                    .accessibilityIdentifier("create-token-\(key)")
                Spacer(minLength: 0)
                Button(String(localized: "Remove Account…")) { isConfirmingRemoval = true }
                    .accessibilityIdentifier("remove-account-\(key)")
            }
        }
        .task { await loadSource() }
        .confirmationDialog(String(localized: "Remove the \(String(describing: account.title)) account?"), isPresented: $isConfirmingRemoval) {
            Button(String(localized: "Remove Account"), role: .destructive, action: remove)
            Button(String(localized: "Cancel"), role: .cancel) {}
        } message: {
            Text(removalMessage)
        }
    }

    @ViewBuilder private var tokenField: some View {
        if source == .personalAccessToken {
            HStack(spacing: TawnySpace.s6) {
                Text(String(localized: "A personal access token is saved."))
                    .foregroundStyle(TawnyColor.textSecondary)
                Spacer(minLength: 0)
                Button(String(localized: "Remove Token")) {
                    pullRequests.removePersonalToken(for: account)
                    test = .idle
                    Task { await loadSource() }
                }
                .controlSize(.small)
                .accessibilityIdentifier("remove-token-\(key)")
            }
        } else {
            HStack(spacing: TawnySpace.s6) {
                SecureField(String(localized: "Personal access token"), text: $pasted, prompt: Text(String(localized: "Paste a personal access token")))
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(saveToken)
                    .accessibilityIdentifier("token-field-\(key)")
                Button(String(localized: "Save"), action: saveToken)
                    .disabled(pasted.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if let saveError {
                Label(saveError, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(TawnyColor.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder private var testResult: some View {
        switch test {
        case .idle, .failed:
            EmptyView()
        case .testing:
            ProgressView().controlSize(.small)
            Text(String(localized: "Connecting…")).foregroundStyle(TawnyColor.textSecondary)
        case let .connected(login):
            Label(String(localized: "Connected as \(String(describing: login))"), systemImage: "checkmark.circle.fill")
                .foregroundStyle(TawnyColor.success)
                .accessibilityIdentifier("connection-result-\(key)")
        }
    }

    /// The failure: what, why and what next.
    private func problem(_ error: ForgeError) -> some View {
        let copy = PullRequestPresentation.errorCopy(error, kind: kind, host: account.host)
        return Label {
            VStack(alignment: .leading, spacing: TawnySpace.s2) {
                Text(copy.title).fontWeight(.medium)
                Text(LocalizedStringKey(copy.message)).foregroundStyle(TawnyColor.textSecondary)
            }
        } icon: {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(TawnyColor.warning)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("account-problem-\(key)")
    }

    private var footer: String {
        let scopes = switch kind {
        case .github: String(localized: "(fine-grained with read-only Pull requests and Commit statuses, or classic with repo)")
        case .gitlab: String(localized: "with the read_api scope")
        }
        return String(localized: "Tawny only reads each branch’s \(String(describing: kind.requestNoun)), checks and reviews. It uses \(String(describing: kind.cliName))’s sign-in ")
            + String(localized: "for \(String(describing: account.hostname)) when there is one, otherwise a token \(String(describing: scopes)).")
    }

    private var removalMessage: String {
        let status = String(localized: "Its repositories stop showing \(String(describing: kind.requestNoun)) status.")
        return source == .personalAccessToken
            ? status + String(localized: " Its token is deleted from your Keychain.")
            : status + String(localized: " \(String(describing: kind.cliName))’s own sign-in isn’t changed.")
    }

    private func remove() {
        if source == .personalAccessToken {
            pullRequests.removePersonalToken(for: account)
        }
        settings.removeForgeAccount(account.id)
        onRemove()
    }

    private func loadSource() async {
        source = await pullRequests.tokenSource(for: account)
        hasCheckedSource = true
    }

    private func saveToken() {
        let token = pasted.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !token.isEmpty else { return }
        do {
            try pullRequests.savePersonalToken(token, for: account)
            pasted = ""
            saveError = nil
            Task {
                await loadSource()
                runTest()
            }
        } catch {
            saveError = String(localized: "The token couldn’t be saved in your Keychain. Check that the login keychain is unlocked, then try again.")
        }
    }

    private func runTest() {
        test = .testing
        Task {
            switch await pullRequests.testConnection(account) {
            case let .success(login):
                test = .connected(login)
                settings.updateForgeAccount(account.id) { $0.login = login }
            case let .failure(error):
                test = .failed(error)
            }
        }
    }
}
