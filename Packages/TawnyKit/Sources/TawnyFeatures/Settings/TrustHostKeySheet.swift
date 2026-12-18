import SwiftUI
import TawnyCore
import TawnyDesign

/// Trust Host Key…: the host's SSH keys and their fingerprints, checked against the ones github.com
/// and gitlab.com publish, before they go in `~/.ssh/known_hosts`. Keys that don't match a site's
/// published ones can't be trusted from here.
struct TrustHostKeySheet: View {
    let account: ForgeAccount
    let ssh: SSHSetup
    let onTrusted: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var keys: [SSHHostKey]?
    @State private var problem: String?

    private var verdict: SSHHostKeyVerdict? {
        keys.map { SSHSetup.verdict($0, hostname: account.hostname) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: TawnySpace.s12) {
            Text(String(localized: "Trust Host Key"))
                .font(.headline)

            if let keys {
                if keys.isEmpty {
                    message(
                        String(localized: "\(String(describing: account.hostname)) didn’t answer on port 22. Check your connection or VPN, then try again."),
                        isProblem: true
                    )
                } else {
                    Text(String(localized: "\(String(describing: account.hostname)) offers these keys:"))
                    fingerprints(keys)
                    verdictText
                }
            } else {
                HStack(spacing: TawnySpace.s6) {
                    ProgressView().controlSize(.small)
                    Text(String(localized: "Asking \(String(describing: account.hostname)) for its keys…"))
                        .foregroundStyle(TawnyColor.textSecondary)
                }
            }

            if let problem {
                message(problem, isProblem: true)
            }

            HStack {
                Spacer()
                Button(String(localized: "Cancel"), role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button(String(localized: "Trust Host Key"), action: trust)
                    .keyboardShortcut(.defaultAction)
                    .disabled(keys?.isEmpty != false || verdict == .differsFromPublished)
                    .accessibilityIdentifier("ssh-trust-confirm")
            }
        }
        .padding(20)
        .frame(width: 500)
        .task { keys = await ssh.scanHostKeys(account) }
    }

    private func fingerprints(_ keys: [SSHHostKey]) -> some View {
        VStack(alignment: .leading, spacing: TawnySpace.s4) {
            ForEach(keys, id: \.self) { key in
                HStack(alignment: .firstTextBaseline, spacing: TawnySpace.s8) {
                    Text(key.displayType)
                        .frame(width: 60, alignment: .leading)
                        .foregroundStyle(TawnyColor.textSecondary)
                    Text(key.fingerprint ?? "—")
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(TawnySpace.s8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: RoundedRectangle(cornerRadius: TawnyRadius.sm))
        .overlay(RoundedRectangle(cornerRadius: TawnyRadius.sm).strokeBorder(.separator))
        .accessibilityIdentifier("ssh-fingerprints")
    }

    @ViewBuilder private var verdictText: some View {
        switch verdict {
        case .matchesPublished?:
            Label(String(localized: "These match the fingerprints \(String(describing: account.siteName)) publishes."), systemImage: "checkmark.seal.fill")
                .foregroundStyle(TawnyColor.success)
                .accessibilityIdentifier("ssh-verdict")
        case .differsFromPublished?:
            message(
                String(localized: "These don’t match the fingerprints \(String(describing: account.siteName)) publishes, so something between this Mac and ")
                    + String(localized: "\(String(describing: account.hostname)) may be intercepting the connection. Don’t trust them; try another network."),
                isProblem: true
            )
            .accessibilityIdentifier("ssh-verdict")
        case .unpublished?, nil:
            message(
                String(localized: "Tawny can’t check a self-hosted server’s keys. Compare these fingerprints with the ones its admin gives you ")
                    + String(localized: "before trusting them."),
                isProblem: false
            )
            .accessibilityIdentifier("ssh-verdict")
        }
    }

    private func message(_ text: String, isProblem: Bool) -> some View {
        Label(text, systemImage: isProblem ? "exclamationmark.triangle.fill" : "info.circle")
            .foregroundStyle(isProblem ? TawnyColor.warning : TawnyColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func trust() {
        guard let keys else { return }
        do {
            try ssh.trust(keys)
            onTrusted()
            dismiss()
        } catch {
            problem = AccountSSHSection.note(error, ssh: ssh).text
        }
    }
}
