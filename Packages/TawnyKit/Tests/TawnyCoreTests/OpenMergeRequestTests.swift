import Foundation
@testable import TawnyCore
import XCTest

final class OpenMergeRequestTests: XCTestCase {
    private static func entry(_ number: Int, state: String = "opened") -> String {
        """
        {"iid":\(number),"state":"\(state)","title":"Review \(number)","author":{"username":"alex"},
        "source_branch":"topic/\(number)","target_branch":"release","updated_at":"2026-02-04T12:01:00.500Z"}
        """
    }

    private func project(_ path: String = "group/sub/project") -> ForgeRepository {
        ForgeRepository(kind: .gitlab, path: path, webURL: URL(string: "https://git.example.org/\(path)")!)
    }

    func testAllBranchesAndStates() async throws {
        let session = StubURLProtocol.session { request in
            let path = request.url!.path
            if path.hasSuffix("merge_requests") {
                let rows = (1...5).map { Self.entry($0) } + [Self.entry(6, state: "merged"), Self.entry(7, state: "closed")]
                return .init(body: "[" + rows.joined(separator: ",") + "]")
            }
            let fields = ["\"has_conflicts\":true", "\"work_in_progress\":true", "\"pipeline\":{\"status\":\"failed\"}",
                          "\"head_pipeline\":{\"status\":\"running\"}", "\"draft\":false"]
            return .init(body: "{\"state\":\"opened\"," + fields[Int(request.url!.lastPathComponent)! - 1] + "}")
        }
        let client = HTTPForgeClient(session: session, httpGitLabHost: "git.example.org")
        let rows = try await client.openMergeRequests(project(), token: "test")
        XCTAssertEqual(rows.map(\.status), [.conflict, .draft, .failed, .running, .open])
        XCTAssertEqual(rows[1].url.absoluteString, "http://git.example.org/group/sub/project/-/merge_requests/2")
        XCTAssertTrue(["alex", "REVIEW", "!2", "topic/2", "release", "sub/project"].allSatisfy(rows[1].matches))
        let query = try XCTUnwrap(StubURLProtocol.requests.first?.url?.query)
        XCTAssertTrue(query.contains("scope=all") && query.contains("state=opened"))
        XCTAssertFalse(query.contains("source_branch"))
    }

    func testMissingDetailsPreserveOtherRequests() async throws {
        let session = StubURLProtocol.session { request in
            if request.url!.path.hasSuffix("merge_requests") {
                return .init(body: "[\(Self.entry(1)),\(Self.entry(2))]")
            }
            if request.url!.path.hasSuffix("/1") { return .init(status: 500) }
            return .init(body: #"{"state":"opened","detailed_merge_status":"not_approved"}"#)
        }
        let rows = try await HTTPForgeClient(session: session).openMergeRequests(project(), token: "test")
        XCTAssertEqual(rows.map(\.status), [.unknown, .review])
    }

    func testPagingAndDeduplication() async throws {
        let session = StubURLProtocol.session { request in
            if request.url!.path.hasSuffix("merge_requests") {
                let ids = request.url!.query!.hasSuffix("page=1") ? Array(1...100) : [100, 101]
                return .init(body: "[" + ids.map { Self.entry($0) }.joined(separator: ",") + "]")
            }
            return .init(body: #"{"state":"opened"}"#)
        }
        let rows = try await HTTPForgeClient(session: session).openMergeRequests(project(), token: "test")
        XCTAssertEqual(rows.map(\.number), Array(1...101))
        XCTAssertEqual(StubURLProtocol.requests.count, 103)
    }

    @MainActor
    func testMultipleCheckoutsPartialFailureCacheAndDisable() async {
        let session = StubURLProtocol.session { request in
            if request.url!.absoluteString.contains("denied") { return .init(status: 403) }
            return .init(body: request.url!.path.hasSuffix("merge_requests") ? "[\(Self.entry(4))]" : #"{"state":"opened"}"#)
        }
        let tokens = ForgeTokenProvider(cli: CLITokenReader(directories: []), store: InMemoryTokenStore(["git.example.org": "test"]))
        let inbox = PullRequestStore(client: HTTPForgeClient(session: session), tokens: tokens) { _, _ in nil }
        inbox.accounts = [ForgeAccount(kind: .gitlab, host: "git.example.org")]
        let id = UUID()
        let mapped = [id: project(), UUID(): project(), UUID(): project("group/denied")]
        await inbox.refreshProjects(mapped, force: false)
        XCTAssertEqual(inbox.mergeRequests.count, 1)
        XCTAssertEqual(inbox.requestCount(id), 1)
        XCTAssertEqual(inbox.failedProjects, ["group/denied"])
        await inbox.refreshProjects(mapped, force: false)
        XCTAssertEqual(StubURLProtocol.requests.count, 3)
        inbox.accounts = []
        XCTAssertTrue(inbox.mergeRequests.isEmpty && inbox.projects.isEmpty)
    }
}
