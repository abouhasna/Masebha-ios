import Foundation

/// The calculations of the statistics page (≈ DhikrStats.java, same rules). No database and no
/// screen: DhikrStatsTests covers them with Android's own cases. "daily" is the count of each day,
/// oldest first; a day without taps is missing.
nonisolated enum DhikrStats {
    static let bars = 7   // the bars of a chart

    // MARK: Streaks

    /// The days in a row up to today. Today is not over: until something is counted, the streak up
    /// to yesterday stands.
    static func currentStreak(_ days: Set<StatsDay>, today: StatsDay) -> Int {
        var day = days.contains(today) ? today : today.adding(-1)
        var streak = 0
        while days.contains(day) {
            streak += 1
            day = day.adding(-1)
        }
        return streak
    }

    static func longestStreak(_ days: Set<StatsDay>) -> Int {
        var longest = 0, streak = 0
        var next: StatsDay?
        for day in days.sorted() {
            streak = day == next ? streak + 1 : 1
            longest = max(longest, streak)
            next = day.adding(1)
        }
        return longest
    }

    /// Keeps the days when this wird too was completed. The days before it was added don't need it.
    static func keepCompleted(_ days: Set<StatsDay>, _ completed: Set<StatsDay>, added: StatsDay) -> Set<StatsDay> {
        days.filter { $0 < added || completed.contains($0) }
    }

    // MARK: Charts
    // The first day of each bar, then the day after the last bar (bars + 1 days). Page 0 ends with
    // the current day, week or month; each next page is the 7 before it.

    static func dayStarts(_ today: StatsDay, page: Int) -> [StatsDay] {
        (0...bars).map { today.adding($0 - (bars - 1) - bars * page) }
    }

    /// A week starts on Friday.
    static func weekStarts(_ today: StatsDay, page: Int) -> [StatsDay] {
        let friday = today.adding(-((today.weekday - 6 + 7) % 7))
        return (0...bars).map { friday.adding(7 * ($0 - (bars - 1) - bars * page)) }
    }

    static func monthStarts(_ today: StatsDay, page: Int) -> [StatsDay] {
        let parts = today.parts
        let first = StatsDay(year: parts.year, month: parts.month, day: 1).date
        return (0...bars).map { index in
            let months = index - (bars - 1) - bars * page
            return StatsDay(noonUTC: StatsDay.calendar.date(byAdding: .month, value: months, to: first) ?? first)
        }
    }

    /// Hijri months, shifted by the Hijri offset setting like the date in the toolbar.
    static func hijriMonthStarts(_ today: StatsDay, offset: Int, page: Int) -> [StatsDay] {
        let now = hijri(today, offset: offset)
        let first = hijriCalendar.date(from: DateComponents(year: now.year, month: now.month, day: 1, hour: 12)) ?? today.date
        return (0...bars).map { index in
            let months = index - (bars - 1) - bars * page
            let month = hijriCalendar.date(byAdding: .month, value: months, to: first) ?? first
            return StatsDay(noonUTC: month).adding(-offset)
        }
    }

    static func yearStart(_ today: StatsDay) -> StatsDay {
        StatsDay(year: today.parts.year, month: 1, day: 1)
    }

    static func hijriYearStart(_ today: StatsDay, offset: Int) -> StatsDay {
        let year = hijri(today, offset: offset).year
        let first = hijriCalendar.date(from: DateComponents(year: year, month: 1, day: 1, hour: 12)) ?? today.date
        return StatsDay(noonUTC: first).adding(-offset)
    }

    /// The Hijri date of a day, as in the toolbar.
    static func hijri(_ day: StatsDay, offset: Int) -> HijriDate.Parts {
        HijriDate.parts(for: day.date, offsetDays: offset, timeZone: StatsDay.calendar.timeZone)
    }

    private static let hijriCalendar: Calendar = {
        var calendar = Calendar(identifier: .islamicUmmAlQura)
        calendar.timeZone = StatsDay.calendar.timeZone
        return calendar
    }()

    // MARK: Counts

    /// Bar i sums the days from starts[i] to the day before starts[i + 1].
    static func sums(_ daily: [DayCount], starts: [StatsDay]) -> [Int] {
        zip(starts, starts.dropFirst()).map { start, end in sum(daily, from: start, before: end) }
    }

    static func sum(_ daily: [DayCount], from start: StatsDay? = nil, before end: StatsDay? = nil) -> Int {
        daily.reduce(0) { sum, entry in
            if let start, entry.day < start { return sum }
            if let end, entry.day >= end { return sum }
            return sum + entry.count
        }
    }

    /// The day with the biggest count (the latest of equal ones), or nil if nothing was counted.
    static func bestDay(_ daily: [DayCount]) -> DayCount? {
        var best: DayCount?
        for entry in daily where entry.count > 0 && entry.count >= best?.count ?? 0 { best = entry }
        return best
    }

    /// The average of the days with a count.
    static func average(_ daily: [DayCount]) -> Int {
        let days = daily.filter { $0.count > 0 }.count
        return days == 0 ? 0 : Int((Double(sum(daily)) / Double(days)).rounded())
    }

    /// The weekday with the biggest count (1 = Sunday … 7 = Saturday; the first of equal ones).
    static func bestWeekday(_ daily: [DayCount]) -> (weekday: Int, count: Int) {
        let sums = weekdaySums(daily)
        var top = 1
        for weekday in 2...7 where sums[weekday] > sums[top] { top = weekday }
        return (top, sums[top])
    }

    /// The count of each weekday, at its number (1 = Sunday … 7 = Saturday; 0 is not used).
    static func weekdaySums(_ daily: [DayCount]) -> [Int] {
        var sums = Array(repeating: 0, count: 8)
        for entry in daily { sums[entry.day.weekday] += entry.count }
        return sums
    }

    /// The next round number above the total: 100, 250, 500, 1,000, 2,500, 5,000 … nil above a billion.
    static func nextMilestone(_ total: Int) -> Int? {
        var step = 100
        while step <= 100_000_000 {
            for milestone in [step, step / 2 * 5, step * 5] where milestone > total { return milestone }
            step *= 10
        }
        return total < 1_000_000_000 ? 1_000_000_000 : nil
    }
}
