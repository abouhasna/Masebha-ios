import Foundation

/// A calendar day, as a number (1970-01-01 is 0): the days before and after are plain arithmetic,
/// so a clock change (summer time) can never skip or repeat one.
nonisolated struct StatsDay: Hashable, Comparable, Sendable {
    let number: Int

    init(number: Int) {
        self.number = number
    }

    /// A day key, as in the database ("2026-12-18"); nil if it is not a date.
    init?(key: String) {
        let parts = key.split(separator: "-", omittingEmptySubsequences: false).compactMap { Int($0) }
        guard parts.count == 3, (1...12).contains(parts[1]), (1...31).contains(parts[2]) else { return nil }
        self.init(year: parts[0], month: parts[1], day: parts[2])
    }

    init(year: Int, month: Int, day: Int) {
        let date = Self.calendar.date(from: DateComponents(year: year, month: month, day: day)) ?? Date(timeIntervalSince1970: 0)
        self.init(noonUTC: date)
    }

    /// The day of a date of `calendar` (UTC).
    init(noonUTC date: Date) {
        number = Int((date.timeIntervalSince1970 / 86_400).rounded(.down))
    }

    /// The day on the phone's calendar at `date`.
    init(of date: Date) {
        self = StatsDay(key: DayKey.of(date)) ?? StatsDay(noonUTC: date)
    }

    static func today() -> StatsDay { StatsDay(of: Date()) }

    /// Days have no time zone: everything is computed at noon UTC.
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        return calendar
    }()

    var date: Date { Date(timeIntervalSince1970: Double(number) * 86_400 + 43_200) }
    var key: String { DayKey.of(date, calendar: Self.calendar) }

    var parts: (year: Int, month: Int, day: Int) {
        let parts = Self.calendar.dateComponents([.year, .month, .day], from: date)
        return (parts.year ?? 0, parts.month ?? 1, parts.day ?? 1)
    }

    /// 1 = Sunday … 7 = Saturday (1970-01-01 was a Thursday).
    var weekday: Int { ((number + 4) % 7 + 7) % 7 + 1 }

    func adding(_ days: Int) -> StatsDay { StatsDay(number: number + days) }

    static func < (a: StatsDay, b: StatsDay) -> Bool { a.number < b.number }
}

/// What was counted on one day.
nonisolated struct DayCount: Equatable, Sendable {
    let day: StatsDay
    let count: Int
}
