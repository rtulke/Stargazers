import Foundation
import Testing

@testable import StargazersCore

let now = Date(timeIntervalSince1970: 1_800_000_000)

func star(_ user: String, hoursAgo: Double) -> StarEvent {
    StarEvent(userID: user, login: user, date: now.addingTimeInterval(-hoursAgo * 3_600))
}

func snapshot(_ stars: Int, _ events: [StarEvent], older: Bool = false) -> RepositorySnapshot {
    RepositorySnapshot(
        repository: Repository(
            id: "R1", nameWithOwner: "me/tool", url: URL(string: "https://github.com/me/tool")!,
            stars: stars),
        events: events, hasOlderEvents: older)
}

@Suite struct HistoryTests {
    @Test func unchangedSnapshotReportsNothing() {
        let first = snapshot(2, [star("a", hoursAgo: 5), star("b", hoursAgo: 50)])
        var history = RepositoryHistory(snapshot: first, now: now)
        #expect(history.merge(first, now: now) == nil)
        #expect(history.losses.isEmpty)
    }

    @Test func detectsGainAndLossInTheSameInterval() {
        let a = star("a", hoursAgo: 5), b = star("b", hoursAgo: 50), c = star("c", hoursAgo: 1)
        var history = RepositoryHistory(snapshot: snapshot(2, [a, b]), now: now)
        let change = history.merge(snapshot(2, [c, b]), now: now)
        #expect(change?.gained.map(\.login) == ["c"])
        #expect(change?.lost == 1)
        // "a" starred and left within the week, so only "c" and "b" remain as net growth.
        let growth = Growth(histories: [history], period: .week, now: now)
        #expect(growth.gained == 3 && growth.lost == 1 && growth.net == 2)
    }

    @Test func olderStarsMovingIntoThePageAreNotNew() {
        let a = star("a", hoursAgo: 1), b = star("b", hoursAgo: 2), c = star("c", hoursAgo: 3)
        var history = RepositoryHistory(snapshot: snapshot(10, [a, b], older: true), now: now)
        // "a" left; the page of two now reaches one star further back.
        let change = history.merge(snapshot(9, [b, c], older: true), now: now)
        #expect(change?.gained.isEmpty == true)
        #expect(change?.lost == 1)
        #expect(history.coverageStart == c.date)
    }

    @Test func laggingCounterDoesNotLeaveAPhantomLoss() {
        let a = star("a", hoursAgo: 5), b = star("b", hoursAgo: 1)
        var history = RepositoryHistory(snapshot: snapshot(1, [a]), now: now)
        #expect(history.merge(snapshot(1, [b, a]), now: now)?.lost == 1)
        _ = history.merge(snapshot(2, [b, a]), now: now.addingTimeInterval(900))
        #expect(history.losses.isEmpty)
    }

    @Test func gapInTheArchiveIsMarkedAsPartial() {
        var history = RepositoryHistory(snapshot: snapshot(1, [star("a", hoursAgo: 500)]), now: now)
        _ = history.merge(snapshot(900, [star("z", hoursAgo: 1), star("y", hoursAgo: 2)], older: true), now: now)
        #expect(history.losses.isEmpty)
        #expect(Growth(histories: [history], period: .day, now: now).isPartial)
    }

    @Test func pruningKeepsLaterMergesQuiet() {
        let old = star("old", hoursAgo: 24 * 500), a = star("a", hoursAgo: 5)
        var history = RepositoryHistory(snapshot: snapshot(2, [a, old]), now: now)
        #expect(history.events.map(\.login) == ["a"])
        #expect(history.merge(snapshot(2, [a, old]), now: now) == nil)
    }
}

@Suite struct GrowthTests {
    @Test func bucketsAndRate() {
        let history = RepositoryHistory(
            snapshot: snapshot(12, [
                star("a", hoursAgo: 0), star("b", hoursAgo: 30), star("c", hoursAgo: 24 * 20),
            ]), now: now)
        #expect(Growth(histories: [history], period: .day, now: now).gained == 1)
        let week = Growth(histories: [history], period: .week, now: now)
        #expect(week.gained == 2)
        #expect(week.rate == 0.2)
        #expect(week.buckets.map(\.gained) == [0, 0, 0, 0, 0, 1, 1])
        #expect(Growth(histories: [history], period: .month, now: now).gained == 3)
        let year = Growth(histories: [history], period: .year, now: now)
        #expect(year.buckets.count == 12 && year.buckets.last?.gained == 3)
    }

    @Test func noRateWithoutABase() {
        let history = RepositoryHistory(snapshot: snapshot(1, [star("a", hoursAgo: 1)]), now: now)
        #expect(Growth(histories: [history], period: .day, now: now).rate == nil)
    }
}
