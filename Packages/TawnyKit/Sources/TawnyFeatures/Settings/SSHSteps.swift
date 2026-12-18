import Foundation
import TawnyCore

/// One step of an account's Git over SSH checklist: host key, key, repositories.
struct SSHStep: Equatable {
    enum State: Equatable {
        /// Finished: one line, no buttons.
        case done
        /// The next thing to do, or a problem: its button and why.
        case attention
        /// Can't start until the step before is done.
        case waiting
        case checking
        /// Nothing to do here (no repositories use the host).
        case none
    }

    var state: State
    var title: String
    /// Why, and what next, under the title.
    var help: String?
}

/// Turns what's known about a host's SSH into the three steps. Pure, so the rules are tested
/// without views.
enum SSHSteps {
    /// 1. Can SSH talk to the host at all: reachable, and its host key trusted.
    static func hostKey(_ status: SSHStatus?, isChecking: Bool, hostname: String) -> SSHStep {
        switch status {
        case nil:
            SSHStep(state: isChecking ? .checking : .waiting, title: isChecking ? String(localized: "Checking \(String(describing: hostname))…") : String(localized: "Not checked"))
        case .authenticated?, .noKeyAccepted?:
            SSHStep(state: .done, title: String(localized: "Host key trusted"))
        case .hostKeyUnknown?:
            SSHStep(
                state: .attention,
                title: String(localized: "Host key not trusted yet"),
                help: String(localized: "SSH hasn’t connected to \(String(describing: hostname)) before. Trust Host Key… shows its fingerprint first.")
            )
        case .hostKeyChanged?:
            SSHStep(
                state: .attention,
                title: String(localized: "Host key changed"),
                help: String(localized: "\(String(describing: hostname))’s key differs from the one SSH saved. Unless its server was replaced, ask its admin ")
                    + String(localized: "before running `ssh-keygen -R \(String(describing: hostname))`.")
            )
        case .unreachable?:
            SSHStep(
                state: .attention,
                title: String(localized: "Couldn’t reach \(String(describing: hostname))"),
                help: String(localized: "Check your connection or VPN. Tawny checks port 22; a server on another port needs a `Port` line ")
                    + String(localized: "in ~/.ssh/config.")
            )
        case let .failed(line)?:
            SSHStep(state: .attention, title: String(localized: "SSH failed"), help: line)
        }
    }

    /// 2. Does the host accept one of your keys.
    static func key(
        _ status: SSHStatus?,
        hasTawnyKey: Bool,
        needsConfig: Bool,
        siteName: String,
        hostname: String
    ) -> SSHStep {
        switch status {
        case let .authenticated(login)?:
            return SSHStep(state: .done, title: login.map { String(localized: "Key accepted, signed in as \(String(describing: $0))") } ?? String(localized: "Key accepted"))
        case .noKeyAccepted?:
            let help = if !hasTawnyKey {
                String(localized: "\(String(describing: hostname)) didn’t accept any of your SSH keys. Generate a key for it, or add one you have on \(String(describing: siteName)).")
            } else if needsConfig {
                String(localized: "\(String(describing: hostname)) doesn’t accept Tawny’s key yet. Add it to your SSH config and to \(String(describing: siteName)), then check again.")
            } else {
                String(localized: "\(String(describing: hostname)) doesn’t accept Tawny’s key yet. Add it to \(String(describing: siteName)), then check again.")
            }
            return SSHStep(state: .attention, title: String(localized: "No key accepted"), help: help)
        default:
            return SSHStep(state: .waiting, title: String(localized: "Key"), help: String(localized: "Waiting for the host key."))
        }
    }

    /// 3. Do the repositories on the host push and pull over SSH.
    static func repositories(sshWorks: Bool, https: Int, total: Int, includesHTTP: Bool = false) -> SSHStep {
        if total == 0 {
            return SSHStep(state: .none, title: String(localized: "No repositories in Tawny use this host"))
        }
        if https == 0 {
            return SSHStep(
                state: .done,
                title: total == 1 ? String(localized: "The repository here uses SSH") : String(localized: "All \(String(describing: total)) repositories here use SSH")
            )
        }
        let title: String
        if includesHTTP {
            title = String(localized: "\(String(https)) of \(String(total)) repositories are not using SSH")
        } else {
            title = total == 1 ? String(localized: "The repository here still uses HTTPS") : String(localized: "\(String(describing: https)) of \(String(describing: total)) repositories still use HTTPS")
        }
        guard sshWorks else {
            return SSHStep(state: .waiting, title: title, help: String(localized: "Once SSH works, they can switch to it."))
        }
        return SSHStep(state: .attention, title: title)
    }

    /// The closed row's few words: "SSH works", "SSH needs attention", or nothing before a check.
    static func summary(_ status: SSHStatus?) -> String? {
        switch status {
        case nil: nil
        case .authenticated?: String(localized: "SSH works")
        default: String(localized: "SSH needs attention")
        }
    }
}
