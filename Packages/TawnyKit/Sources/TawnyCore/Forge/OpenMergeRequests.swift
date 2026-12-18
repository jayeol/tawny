import Foundation

public struct OpenMergeRequest: Identifiable, Sendable, Equatable {
    public enum Status: Sendable { case open, draft, conflict, failed, running, review, unknown }
    public let project: ForgeRepository
    public let number: Int
    public let title: String
    public let author: String
    public let source: String
    public let target: String
    public let updated: Date
    public let url: URL
    public let status: Status
    public var id: String { "\(project.host)/\(project.path)!\(number)" }

    public func matches(_ text: String) -> Bool {
        text.isEmpty || [project.path, title, author, source, target, "!\(number)"].contains {
            $0.localizedCaseInsensitiveContains(text)
        }
    }
}

protocol MergeRequestListing: Sendable {
    func openMergeRequests(_ project: ForgeRepository, token: String) async throws(ForgeError) -> [OpenMergeRequest]
}

private struct ListEntry: Decodable {
    struct Author: Decodable { let username: String }
    let iid: Int
    let state, title, source_branch, target_branch, updated_at: String
    let author: Author?
}

private struct Details: Decodable {
    let state: String
    let draft, work_in_progress, has_conflicts: Bool?
    let detailed_merge_status: String?
    let head_pipeline, pipeline: GitLabMergeRequest.Pipeline?

    var status: OpenMergeRequest.Status {
        if has_conflicts == true || detailed_merge_status == "conflict" { return .conflict }
        let pipelineStatus = head_pipeline?.status ?? pipeline?.status
        if pipelineStatus == "failed" { return .failed }
        if draft ?? work_in_progress ?? false { return .draft }
        switch pipelineStatus {
        case "running", "pending", "preparing", "created": return .running
        default: break
        }
        if ["not_approved", "requested_changes"].contains(detailed_merge_status) { return .review }
        return .open
    }
}

extension HTTPForgeClient: MergeRequestListing {
    public func openMergeRequests(_ project: ForgeRepository, token: String) async throws(ForgeError) -> [OpenMergeRequest] {
        guard project.kind == .gitlab else { return [] }
        let path = "projects/" + Self.encodeSegment(project.path) + "/merge_requests"
        var result: [OpenMergeRequest] = []
        var seen = Set<Int>()
        var page = 1
        while true {
            let data = try await gitLabGet(path, query: [
                ("state", "opened"), ("scope", "all"), ("order_by", "updated_at"),
                ("sort", "desc"), ("per_page", "100"), ("page", String(page))
            ], host: project.host, token: token)
            let entries = try decode([ListEntry].self, data)
            let previousCount = seen.count
            for entry in entries where entry.state == "opened" && seen.insert(entry.iid).inserted {
                // GitLab omits pipeline results from the list. Only request details for open MRs.
                let status: OpenMergeRequest.Status
                do {
                    let detail = try await gitLabGet("\(path)/\(entry.iid)", host: project.host, token: token)
                    let details = try decode(Details.self, detail)
                    guard details.state == "opened" else { continue }
                    status = details.status
                } catch {
                    switch error {
                    case .repositoryNotFound, .unexpected, .unreachable:
                        status = .unknown
                    default:
                        throw error
                    }
                }
                let date = (try? Date(entry.updated_at, strategy: .iso8601.time(includingFractionalSeconds: true)))
                    ?? (try? Date(entry.updated_at, strategy: .iso8601))
                guard let date, var link = URLComponents(url: project.webURL, resolvingAgainstBaseURL: false)
                else { throw .unexpected(status: 200) }
                // Do not trust links supplied in an HTTP response.
                link.scheme = project.host == httpGitLabHost ? "http" : "https"
                guard let url = link.url?.appendingPathComponent("-/merge_requests/\(entry.iid)")
                else { throw .repositoryNotFound }
                result.append(OpenMergeRequest(
                    project: project, number: entry.iid, title: entry.title, author: entry.author?.username ?? "—",
                    source: entry.source_branch, target: entry.target_branch, updated: date, url: url, status: status
                ))
            }
            if entries.count < 100 { return result }
            guard seen.count > previousCount else { throw .unexpected(status: 200) }
            page += 1
        }
    }
}
