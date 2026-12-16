import Foundation

/// Rolling time window used for growth figures.
public enum Period: String, CaseIterable, Codable, Sendable, Identifiable {
    case day, week, month, year

    public var id: Self { self }

    public var bucketCount: Int {
        switch self {
        case .day: 24
        case .week: 7
        case .month: 30
        case .year: 12
        }
    }

    public var bucketLength: TimeInterval {
        switch self {
        case .day: 3_600
        case .week, .month: 86_400
        case .year: 365 * 86_400 / 12
        }
    }
    public var duration: TimeInterval { Double(bucketCount) * bucketLength }
}

public struct GrowthBucket: Identifiable, Hashable, Sendable {
    public let index: Int
    public let start: Date
    public var gained = 0
    public var lost = 0

    public var id: Int { index }
}

/// Star growth within one period.
public struct Growth: Sendable {
    public let stars: Int
    public let buckets: [GrowthBucket]
    /// True when the archive does not reach back to the start of the period.
    public let isPartial: Bool

    public var gained: Int { buckets.reduce(0) { $0 + $1.gained } }
    public var lost: Int { buckets.reduce(0) { $0 + $1.lost } }
    public var net: Int { gained - lost }

    /// Growth relative to the star count at the start of the period.
    public var rate: Double? {
        let base = stars - net
        return base > 0 ? Double(net) / Double(base) : nil
    }

    public init(histories: some Sequence<RepositoryHistory>, period: Period, now: Date) {
        let start = now.addingTimeInterval(-period.duration)
        var buckets = (0..<period.bucketCount).map {
            GrowthBucket(index: $0, start: start.addingTimeInterval(Double($0) * period.bucketLength))
        }
        // Events newer than `now` (clock skew) count towards the latest bucket.
        func index(for date: Date) -> Int? {
            let offset = date.timeIntervalSince(start)
            guard offset >= 0 else { return nil }
            return min(Int(offset / period.bucketLength), period.bucketCount - 1)
        }

        var stars = 0
        var isPartial = false
        for history in histories {
            stars += history.repository.stars
            if let coverage = history.coverageStart, coverage > start { isPartial = true }
            for event in history.events {
                guard let index = index(for: event.date) else { break }
                buckets[index].gained += 1
            }
            for loss in history.losses {
                if let index = index(for: loss.date) { buckets[index].lost += loss.count }
            }
        }
        self.stars = stars
        self.buckets = buckets
        self.isPartial = isPartial
    }
}
