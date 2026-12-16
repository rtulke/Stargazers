import Foundation
import Testing

@testable import StargazersCore

@Suite struct SearchTests {
    private let chart = Repository(
        id: "R", nameWithOwner: "robert/chart", url: URL(string: "https://github.com/robert/chart")!,
        stars: 1, languageName: "Swift")

    @Test func ownLoginIsNotSearched() {
        #expect(!chart.matches("robert", account: "robert"))
        #expect(chart.matches("robert", account: "someone"))
    }

    @Test func matchesNameAndLanguageIgnoringCase() {
        #expect(chart.matches("CHA", account: "robert"))
        #expect(chart.matches("swift", account: "robert"))
        #expect(chart.matches("", account: "robert"))
        #expect(!chart.matches("rust", account: "robert"))
    }
}
