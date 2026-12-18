import AppKit
import SwiftUI
import TawnyCore
import TawnyDesign

/// An account's Git over SSH, in its row under the token, as a checklist: the host key, a key the
/// host accepts, then the repositories on the host using SSH. Only the next unfinished step has a
/// button; finished ones are a line each. The token is for the forge's API; this is what Git's
/// fetch, pull and push use.
struct AccountSSHSection: View {
    let account: ForgeAccount
    let pullRequests: PullRequestStore
    /// Whether a token is there to add the key with; without one, the key is copied and the site opened.
    let hasToken: Bool
    /// For the repositories on this host that still use HTTPS.
    let repositories: RepositoryStore?

    @State private var isWorking = false
    /// Check Again (or the check when the row opens) is running.
    @State private var isChecking = false
    @State private var checkedAt: Date?
    @State private var key: SSHKey?
    @State private var configAddition: String?
    /// What the key step's last actions did ("Made ~/.ssh/tawny_…", "The token can’t add SSH keys…").
    @State private var notes: [Note] = []
    @State private var sheet: Sheet?

    struct Note: Hashable {
        var text: String
        var isProblem = false
    }

    enum Sheet: Identifiable {
        case generate, config, hostKey
        var id: Self {
            self
        }
    }

    private var ssh: SSHSetup {
        pullRequests.ssh
    }

    private var status: SSHStatus? {
        pullRequests.sshStatuses[account.id]
    }

    /// Stable across launches for UI tests: one account per host.
    private var id: String {
        account.host
    }

    var body: some View {
        let hostKey = SSHSteps.hostKey(status, isChecking: isChecking, hostname: account.hostname)
        let keyStep = SSHSteps.key(
            status,
            hasTawnyKey: key != nil,
            needsConfig: configAddition != nil,
            siteName: account.siteName,
            hostname: account.hostname
        )
        let onHost = repositories?.repositories(on: account.hostname) ?? []
        let https = repositories?.httpsRepositories(on: account.hostname) ?? []
        let repositoriesStep = SSHSteps.repositories(
            sshWorks: status?.isAuthenticated == true,
            https: https.count,
            total: onHost.count,
            includesHTTP: https.contains { item in
                repositories?.trackedRemotes[item.id]?.url.lowercased().hasPrefix("http://") == true
            }
        )

        VStack(alignment: .leading, spacing: TawnySpace.s8) {
            HStack {
                SettingsSectionHeading(String(localized: "Git over SSH"))
                Spacer(minLength: 0)
                Group {
                    if isChecking {
                        ProgressView().controlSize(.mini)
                        Text(String(localized: "Checking…"))
                    } else if let checkedAt {
                        Text(String(localized: "Checked \(String(describing: checkedAt.formatted(date: .omitted, time: .standard)))"))
                    }
                }
                .font(.caption)
                .foregroundStyle(TawnyColor.textSecondary)
                .accessibilityIdentifier("ssh-checked-\(id)")
                Button(String(localized: "Check Again")) { Task { await check() } }
                    .controlSize(.small)
                    .disabled(isWorking || isChecking)
                    .help(String(localized: "Asks \(String(describing: account.hostname)) again over SSH and re-reads the repositories’ remotes."))
                    .accessibilityIdentifier("ssh-check-\(id)")
            }

            SSHStepRow(number: 1, step: hostKey, identifier: "ssh-step-host-key-\(id)") {
                if status == .hostKeyUnknown {
                    Button(String(localized: "Trust Host Key…")) { sheet = .hostKey }
                        .disabled(isWorking)
                        .accessibilityIdentifier("ssh-trust-\(id)")
                }
            }

            SSHStepRow(number: 2, step: keyStep, identifier: "ssh-step-key-\(id)") {
                if keyStep.state == .attention {
                    keyActions
                }
                notesView
            }

            SSHStepRow(number: 3, step: repositoriesStep, identifier: "ssh-step-repositories-\(id)") {
                if repositoriesStep.state == .attention, let repositories {
                    SSHRepositoriesSection(account: account, repositories: repositories, items: https)
                }
            }
        }
        .task {
            await check()
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .generate:
                GenerateKeySheet(account: account, ssh: ssh, hasToken: hasToken) { choice in
                    Task { await generate(choice) }
                }
            case .hostKey:
                TrustHostKeySheet(account: account, ssh: ssh) {
                    Task { await check() }
                }
            case .config:
                if let key, let configAddition {
                    SSHConfigSheet(path: ssh.display(ssh.configURL), addition: configAddition) {
                        notes = []
                        addToConfig(key)
                        Task { await check() }
                    }
                }
            }
        }
    }

    // MARK: - Step 2

    /// No key accepted: Generate Key…, or what's left for Tawny's key (its config block, the site).
    @ViewBuilder private var keyActions: some View {
        if let key {
            VStack(alignment: .leading, spacing: TawnySpace.s6) {
                HStack(spacing: TawnySpace.s6) {
                    Text(ssh.display(key.privateKeyURL))
                        .font(.callout.monospaced())
                        .foregroundStyle(TawnyColor.textSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("ssh-key-path-\(id)")
                    Spacer(minLength: 0)
                    Button(String(localized: "Copy Public Key")) { copy(key) }
                        .controlSize(.small)
                        .accessibilityIdentifier("ssh-copy-key-\(id)")
                }
                HStack(spacing: TawnySpace.s8) {
                    if configAddition != nil {
                        Button(String(localized: "Add to SSH Config…")) { sheet = .config }
                            .accessibilityIdentifier("ssh-config-\(id)")
                    }
                    Button(String(localized: "Add Key to \(String(describing: account.siteName))")) { Task { await upload(key) } }
                        .accessibilityIdentifier("ssh-upload-\(id)")
                }
                .disabled(isWorking)
            }
        } else {
            Button(String(localized: "Generate Key…")) { sheet = .generate }
                .disabled(isWorking)
                .accessibilityIdentifier("ssh-generate-\(id)")
        }
    }

    private var notesView: some View {
        ForEach(notes, id: \.self) { note in
            Label(note.text, systemImage: note.isProblem ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.callout)
                .foregroundStyle(note.isProblem ? TawnyColor.warning : TawnyColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("ssh-note-\(id)")
        }
    }

    // MARK: - Actions

    private func reloadKey() {
        key = ssh.existingKey(for: account)
        configAddition = key.flatMap(ssh.configAddition)
    }

    /// SSH again, plus Tawny's key and every repository's remote, which may have changed outside Tawny.
    private func check() async {
        isChecking = true
        reloadKey()
        await repositories?.loadTrackedRemotes()
        await pullRequests.checkSSH(account)
        checkedAt = Date()
        isChecking = false
    }

    private func generate(_ choice: GenerateKeySheet.Choice) async {
        isWorking = true
        notes = []
        defer { isWorking = false }
        do {
            key = try await ssh.generate(for: account, passphrase: choice.passphrase, comment: Self.keyTitle)
        } catch {
            reloadKey()
            notes.append(Self.note(error, ssh: ssh))
            guard case .keychainFailed = error else { return }
        }
        guard let key else { return }
        notes.append(Note(text: String(localized: "Made \(String(describing: ssh.display(key.privateKeyURL))).")))
        if choice.addToConfig {
            addToConfig(key)
        }
        configAddition = ssh.configAddition(for: key)
        if choice.upload {
            await upload(key)
        }
        await pullRequests.checkSSH(account)
    }

    private func addToConfig(_ key: SSHKey) {
        do {
            let backup = try ssh.addToConfig(key)
            let saved = backup.map { String(localized: " Its old version is \(String(describing: ssh.display($0))).") } ?? ""
            notes.append(Note(text: String(localized: "Added the key to \(String(describing: ssh.display(ssh.configURL))).\(String(describing: saved))")))
        } catch {
            notes.append(Self.note(error, ssh: ssh))
        }
        configAddition = ssh.configAddition(for: key)
    }

    private func upload(_ key: SSHKey) async {
        guard hasToken else {
            pasteOnSite(key, because: String(localized: "There’s no token to add it with"))
            return
        }
        isWorking = true
        defer { isWorking = false }
        switch await pullRequests.addSSHKey(key, title: Self.keyTitle, for: account) {
        case .success(.added):
            notes.append(Note(text: String(localized: "Added the key to \(String(describing: account.siteName)).")))
            await pullRequests.checkSSH(account)
        case .success(.alreadyAdded):
            notes.append(Note(text: String(localized: "\(String(describing: account.siteName)) already has this key.")))
            await pullRequests.checkSSH(account)
        case .failure(.notPermitted), .failure(.forge(.noToken)):
            pasteOnSite(key, because: String(localized: "The token can’t add SSH keys"))
        case let .failure(.forge(error)):
            let copy = PullRequestPresentation.errorCopy(error, kind: account.kind, host: account.host)
            notes.append(Note(text: String(localized: "The key wasn’t added: \(String(describing: copy.title))"), isProblem: true))
        }
    }

    /// Copies the key and opens the site's page for it.
    private func pasteOnSite(_ key: SSHKey, because reason: String) {
        copy(key)
        NSWorkspace.shared.open(account.newSSHKeyURL)
        let scope = account.kind == .github
            ? String(localized: "To let Tawny add keys, give a classic token admin:public_key, or run ")
            + String(localized: "gh auth refresh -h \(String(describing: account.hostname)) -s admin:public_key.")
            : String(localized: "To let Tawny add keys, use a token with the api scope.")
        notes.append(Note(
            text: String(localized: "\(String(describing: reason)), so the public key is copied. Paste it on the \(String(describing: account.siteName)) page that opened, then ")
                + String(localized: "check again. \(String(describing: scope))"),
            isProblem: true
        ))
    }

    private func copy(_ key: SSHKey) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(key.publicKey, forType: .string)
    }
}

extension AccountSSHSection {
    /// The key's comment and its title on the site: "Tawny on MacBook Pro".
    static var keyTitle: String {
        "Tawny on \(Host.current().localizedName ?? "Mac")"
    }

    static func note(_ error: SSHSetupError, ssh: SSHSetup) -> Note {
        let text = switch error {
        case let .keyExists(url):
            String(localized: "\(String(describing: ssh.display(url))) already exists, so no key was made. Tawny never replaces a key.")
        case let .generateFailed(line):
            String(localized: "The key wasn’t made: \(String(describing: line))")
        case let .keychainFailed(line):
            String(localized: "The key was made, but its passphrase isn’t in your Keychain (\(String(describing: line))). Git can’t use it without asking.")
        case let .configUnwritable(reason):
            String(localized: "The SSH config wasn’t changed: \(String(describing: reason))")
        case let .knownHostsUnwritable(reason):
            String(localized: "The host key wasn’t trusted: \(String(describing: reason))")
        }
        return Note(text: text, isProblem: true)
    }
}

/// One checklist step: its state as a symbol and in words (never colour alone), why and what next,
/// then its buttons. VoiceOver reads "Step 2 of 3, Key accepted…".
struct SSHStepRow<Content: View>: View {
    let number: Int
    let step: SSHStep
    let identifier: String
    @ViewBuilder let content: Content

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: TawnySpace.s8) {
            icon
                .frame(width: 16)
            VStack(alignment: .leading, spacing: TawnySpace.s4) {
                Text(step.title)
                    .fontWeight(step.state == .attention ? .medium : .regular)
                    .foregroundStyle(
                        step.state == .waiting || step.state == .none ? TawnyColor.textSecondary : TawnyColor
                            .textPrimary
                    )
                    .fixedSize(horizontal: false, vertical: true)
                if let help = step.help {
                    Text(LocalizedStringKey(help))
                        .font(.callout)
                        .foregroundStyle(TawnyColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                content
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(String(localized: "Step \(String(describing: number)) of 3, \(String(describing: step.title))"))
        .accessibilityIdentifier(identifier)
    }

    @ViewBuilder private var icon: some View {
        switch step.state {
        case .done:
            Image(systemName: "checkmark.circle.fill").foregroundStyle(TawnyColor.success)
        case .attention:
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(TawnyColor.warning)
        case .waiting:
            Image(systemName: "circle.dashed").foregroundStyle(TawnyColor.textSecondary)
        case .checking:
            ProgressView().controlSize(.mini)
        case .none:
            Image(systemName: "minus.circle").foregroundStyle(TawnyColor.textSecondary)
        }
    }
}

/// "Pull request status", "Git over SSH": a part of an open account row.
struct SettingsSectionHeading: View {
    let title: String

    init(_ title: String) {
        self.title = title
    }

    var body: some View {
        Text(title)
            .font(TawnyType.section.font)
            .foregroundStyle(TawnyColor.textSecondary)
            .accessibilityAddTraits(.isHeader)
    }
}
