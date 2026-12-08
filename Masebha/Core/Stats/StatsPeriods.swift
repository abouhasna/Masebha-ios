import Foundation

/// The bars of the statistics charts (≈ StatsPage on Android): the last 7 days, the last 7 weeks
/// (a week starts on Friday), the last 7 months (Hijri or Gregorian) and this year's start.
/// Pure logic: no database, no screen. Days are "yyyy-MM-dd" keys, compared as text.
nonisolated enum StatsPeriods {
    static let bars = 7

    /// One bar: the first day it counts, and its name under the bar.
    struct Bar: Equatable, Sendable {
        let start: String
        let label: String
    }

    struct Months: Equatable, Sendable {
        let bars: [Bar]
        /// The first day of this (Hijri or Gregorian) year, and the year's number.
        let yearStart: String
        let year: Int
    }

    /// Today last, named `todayLabel`; the others by weekday ("Sun" / "الأحد").
    static func days(today: Date, timeZone: TimeZone, language: AppLanguage, todayLabel: String) -> [Bar] {
        let calendar = gregorian(timeZone)
        let names = formatter("EEE", timeZone: timeZone, language: language)
        return (0..<bars).map { index in
            let day = calendar.date(byAdding: .day, value: index - (bars - 1), to: today) ?? today
            return Bar(start: DayKey.of(day, calendar: calendar),
                       label: index == bars - 1 ? todayLabel : names.string(from: day))
        }
    }

    /// Weeks from Friday to Thursday: "Week 1" (the oldest) to "Week 6", then "This week".
    static func weeks(today: Date, timeZone: TimeZone, weekLabel: (Int) -> String, thisWeekLabel: String) -> [Bar] {
        let calendar = gregorian(timeZone)
        let weekday = calendar.component(.weekday, from: today)   // 1 = Sunday … 6 = Friday
        let sinceFriday = (weekday - 6 + 7) % 7
        let thisFriday = calendar.date(byAdding: .day, value: -sinceFriday, to: today) ?? today
        return (0..<bars).map { index in
            let start = calendar.date(byAdding: .day, value: 7 * (index - (bars - 1)), to: thisFriday) ?? thisFriday
            return Bar(start: DayKey.of(start, calendar: calendar),
                       label: index == bars - 1 ? thisWeekLabel : weekLabel(index + 1))
        }
    }

    /// The last 7 Gregorian months ("Jan" / "يناير") and January 1st of this year.
    static func gregorianMonths(today: Date, timeZone: TimeZone, language: AppLanguage) -> Months {
        let calendar = gregorian(timeZone)
        let parts = calendar.dateComponents([.year, .month], from: today)
        let thisMonth = calendar.date(from: DateComponents(year: parts.year, month: parts.month, day: 1)) ?? today
        let names = formatter("MMM", timeZone: timeZone, language: language)
        let list = (0..<bars).map { index in
            let month = calendar.date(byAdding: .month, value: index - (bars - 1), to: thisMonth) ?? thisMonth
            return Bar(start: DayKey.of(month, calendar: calendar), label: names.string(from: month))
        }
        let year = parts.year ?? 0
        return Months(bars: list, yearStart: String(format: "%04d-01-01", year), year: year)
    }

    /// The last 7 Hijri (Umm al-Qura) months and the first day of this Hijri year, shifted by the
    /// Hijri offset setting like the date at the top of the Azkar screen (Android's rule).
    static func hijriMonths(today: Date, timeZone: TimeZone, offsetDays: Int, language: AppLanguage) -> Months {
        let calendar = gregorian(timeZone)
        var hijri = Calendar(identifier: .islamicUmmAlQura)
        hijri.timeZone = timeZone
        let shifted = calendar.date(byAdding: .day, value: offsetDays, to: today) ?? today
        let parts = hijri.dateComponents([.year, .month], from: shifted)
        let thisMonth = hijri.date(from: DateComponents(year: parts.year, month: parts.month, day: 1)) ?? shifted
        let names = language == .arabic ? HijriDate.arabicMonthNames : HijriDate.englishMonthNames

        /// The Gregorian day on which a Hijri day starts, after the offset.
        func key(_ hijriDay: Date) -> String {
            DayKey.of(calendar.date(byAdding: .day, value: -offsetDays, to: hijriDay) ?? hijriDay, calendar: calendar)
        }

        let list = (0..<bars).map { index in
            let month = hijri.date(byAdding: .month, value: index - (bars - 1), to: thisMonth) ?? thisMonth
            let number = min(max(hijri.component(.month, from: month), 1), 12)
            return Bar(start: key(month), label: names[number - 1])
        }
        let year = parts.year ?? 0
        let firstDay = hijri.date(from: DateComponents(year: year, month: 1, day: 1)) ?? thisMonth
        return Months(bars: list, yearStart: key(firstDay), year: year)
    }

    /// Bar i adds up the days from its start to the day before the next bar's start; the last bar
    /// goes up to the newest day. Days before the first bar are left out.
    static func sums(_ daily: [String: Int], starts: [String]) -> [Int] {
        var sums = Array(repeating: 0, count: starts.count)
        for (day, count) in daily {
            if let index = starts.lastIndex(where: { $0 <= day }) {
                sums[index] += count
            }
        }
        return sums
    }

    /// The sum of every day from `start` on.
    static func total(_ daily: [String: Int], from start: String) -> Int {
        daily.reduce(0) { $1.key >= start ? $0 + $1.value : $0 }
    }

    private static func gregorian(_ timeZone: TimeZone) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    private static func formatter(_ format: String, timeZone: TimeZone, language: AppLanguage) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.locale = language.locale
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = format
        return formatter
    }
}
