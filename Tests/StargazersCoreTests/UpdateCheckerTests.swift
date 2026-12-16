import Foundation
import Testing

@testable import StargazersCore

@Suite struct UpdateCheckerTests {
    private func checker(status: Int = 200, _ body: String) -> UpdateChecker {
        UpdateChecker(repository: "me/app") { request in
            // The check is anonymous; no credentials may be attached.
            #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
            return (
                Data(body.utf8),
                HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
            )
        }
    }

    @Test(arguments: [
        ("1.2.0", "1.1.9", true), ("1.10.0", "1.9.0", true), ("2.0", "1.9.9", true),
        ("1.2.0", "1.2.0", false), ("1.2", "1.2.0", false), ("1.1.0", "1.2.0", false),
        ("2.0-beta", "1.0", false), ("1.2.0", "dev", false),
    ])
    func comparesVersions(candidate: String, current: String, expected: Bool) {
        #expect(UpdateChecker.isVersion(candidate, newerThan: current) == expected)
    }

    @Test func reportsOnlyNewerReleases() async throws {
        let checker = checker(#"{"tag_name":"v1.3.0"}"#)
        #expect(try await checker.newerVersion(than: "1.2.0") == "1.3.0")
        #expect(try await checker.newerVersion(than: "1.3.0") == nil)
    }

    @Test func missingReleaseIsNotAnError() async throws {
        #expect(try await checker(status: 404, "{}").newerVersion(than: "1.0.0") == nil)
    }
}
