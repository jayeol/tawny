import Foundation
import TawnyCore
import TawnyDesign

/// Pull request status in words (Phase 20). Pure, so the copy is testable without a forge.
public enum PullRequestPresentation {
    /// The badge for a repository's status: its pull request, or why its status is unavailable.
    /// Nothing while loading, and nothing for a branch without a pull request.
    public static func badge(_ status: PullRequestStore.Status?) -> PullRequestBadgeModel? {
        guard let status else { return nil }
        let kind = status.target.repository.kind
        switch status.state {
        case .loading, .loaded(.none):
            return nil
        case let .loaded(.pullRequest(request)):
            return PullRequestBadgeModel(noun: kind.requestNoun, content: .request(
                number: kind.numberPrefix + String(request.number),
                title: request.title,
                state: PullRequestBadgeModel.State(rawValue: request.state.rawValue) ?? .open,
                checks: PullRequestBadgeModel.Checks(rawValue: request.checks.rawValue) ?? .none,
                review: request.review.flatMap { PullRequestBadgeModel.Review(rawValue: $0.rawValue) }
            ))
        case let .failed(error):
            guard error != .cancelled else { return nil }
            let copy = errorCopy(
                error,
                kind: kind,
                host: status.target.repository.host,
                repository: status.target.repository.path
            )
            return PullRequestBadgeModel(noun: kind.requestNoun, content: .unavailable(reason: copy.title + ". " + copy.message))
        }
    }

    /// Open Pull Request, or Create Pull Request… for a pushed branch with none.
    public enum MenuAction: Equatable, Sendable {
        case open(title: String, url: URL)
        case create(title: String, url: URL)

        public var title: String {
            switch self {
            case let .open(title, _), let .create(title, _): title
            }
        }

        public var url: URL {
            switch self {
            case let .open(_, url), let .create(_, url): url
            }
        }

        public var systemImage: String {
            switch self {
            case .open: "arrow.triangle.pull"
            case .create: "plus.circle"
            }
        }
    }

    public static func menuAction(_ status: PullRequestStore.Status?) -> MenuAction? {
        guard let status else { return nil }
        let kind = status.target.repository.kind
        switch status.state {
        case let .loaded(.pullRequest(request)):
            return .open(title: String(localized: "Open \(String(describing: kind.requestTitle))"), url: request.url)
        case .loaded(.none(isDefaultBranch: false)) where status.target.isPushed:
            return .create(
                title: String(localized: "Create \(String(describing: kind.requestTitle))…"),
                url: status.target.repository.newRequestURL(branch: status.target.branch)
            )
        default:
            return nil
        }
    }

    /// What went wrong, why, and what to do next (copy rules: no first person, the forge's own words).
    /// A self-hosted forge is named by its host.
    public static func errorCopy(
        _ error: ForgeError,
        kind: ForgeKind,
        host: String? = nil,
        repository: String? = nil,
        now: Date = Date()
    ) -> (title: String, message: String) {
        let host = host ?? kind.defaultHost
        let site = kind.siteName(host: host)
        let login = host == kind.defaultHost ? "\(kind.cliName) auth login" : "\(kind.cliName) auth login --hostname \(host)"
        let signIn = String(localized: "Sign in with `\(String(describing: login))`, or add a token in Settings → Accounts")
        switch error {
        case .noToken:
            return (
                String(localized: "No \(String(describing: site)) token"),
                String(localized: "Tawny reads \(String(describing: kind.requestNoun))s with \(String(describing: kind.cliName))’s sign-in or a personal access token. \(String(describing: signIn)).")
            )
        case .tokenRejected:
            return (String(localized: "\(String(describing: site)) rejected the token"), String(localized: "It may have expired or been revoked. \(String(describing: signIn))."))
        case .ssoRequired:
            return (
                String(localized: "\(String(describing: site)) needs single sign-on"),
                String(localized: "The organisation uses SAML single sign-on and the token isn’t authorised for it. ")
                    + String(localized: "Authorise the token for the organisation on \(String(describing: site)), then test the connection again.")
            )
        case let .rateLimited(resetsAt):
            let when = resetsAt.map { "after " + $0.formatted(
                date: Calendar.current.isDate($0, inSameDayAs: now) ? .omitted : .abbreviated,
                time: .shortened
            ) }
                ?? String(localized: "in a few minutes")
            return (String(localized: "\(String(describing: site))’s rate limit was reached"), String(localized: "Too many requests for this token. Tawny asks again \(String(describing: when))."))
        case .unreachable:
            return (String(localized: "Couldn’t reach \(String(describing: site))"), String(localized: "Check your connection or VPN. Tawny asks again the next time the popover opens."))
        case .repositoryNotFound:
            let name = repository.map { "`\($0)`" } ?? String(localized: "the repository")
            return (
                String(localized: "\(String(describing: site)) didn’t find \(String(describing: name))"),
                String(localized: "The token may not have access to it. ")
                    + String(localized: "Check the token’s repository access, or sign in with an account that has it.")
            )
        case let .unexpected(status):
            let code = status == 200 ? String(localized: "an unreadable answer") : String(localized: "an error (\(String(describing: status)))")
            return (String(localized: "\(String(describing: site)) answered with \(String(describing: code))"), String(localized: "Tawny asks again the next time the popover opens."))
        case .cancelled:
            return (String(localized: "Cancelled"), "")
        }
    }

    /// Settings → Accounts: where the token comes from.
    public static func sourceDescription(_ source: TokenSource?, kind: ForgeKind) -> String {
        switch source {
        case let .cli(name)?: String(localized: "Using \(String(describing: name))’s sign-in")
        case .personalAccessToken?: String(localized: "Using the personal access token in your Keychain")
        case nil: String(localized: "No token yet")
        }
    }
}
