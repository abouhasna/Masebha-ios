import Foundation
import Testing
@testable import Masebha

/// The calculations of the statistics page: Android's own test cases (DhikrStatsTest.java), so both
/// apps show the same numbers. 2026-12-18 is a Friday.
struct DhikrStatsTests {
    private let today = StatsDay(key: "2026-12-18")!

    private func day(_ key: String) -> StatsDay { StatsDay(key: key)! }
    private func days(_ keys: String...) -> Set<StatsDay> { Set(keys.map { StatsDay(key: $0)! }) }
    private func counted(_ counts: KeyValuePairs<String, Int>) -> [DayCount] {
        counts.map { DayCount(day: StatsDay(key: $0.key)!, count: $0.value) }
    }

    // MARK: Days

    @Test func daysCrossMonthsYearsAndLeapDays() {
        #expect(day("2026-12-31").adding(1).key == "2027-01-01")
        #expect(day("2027-01-01").adding(-1).key == "2026-12-31")
        #expect(day("2028-02-28").adding(1).key == "2028-02-29")
        #expect(day("2027-02-28").adding(1).key == "2027-03-01")
        #expect(day("2026-12-18").weekday == 6)   // Friday (1 = Sunday)
        #expect(day("2026-12-20").weekday == 1)
    }

    @Test func aYearHas365DifferentDays() {
        var year: Set<StatsDay> = []
        var next = day("2026-01-01")
        for _ in 0..<365 {
            #expect(StatsDay(key: next.key) == next)
            year.insert(next)
            next = next.adding(1)
        }
        #expect(next.key == "2027-01-01")
        #expect(year.count == 365)
        #expect(DhikrStats.currentStreak(year, today: day("2026-12-31")) == 365)
        #expect(DhikrStats.longestStreak(year) == 365)
    }

    @Test func onlyRealDayKeysAreRead() {
        #expect(StatsDay(key: "2026-13-01") == nil)
        #expect(StatsDay(key: "2026-12") == nil)
        #expect(StatsDay(key: "20261218") == nil)
        #expect(StatsDay(key: "") == nil)
    }

    @Test func theDayIsThePhonesDay() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(StatsDay(of: now).key == DayKey.of(now))
    }

    // MARK: Streaks

    @Test func streakCountsTheDaysInARowUpToToday() {
        #expect(DhikrStats.currentStreak(days("2026-12-14", "2026-12-16", "2026-12-17", "2026-12-18"), today: today) == 3)
        #expect(DhikrStats.currentStreak(days("2026-12-18"), today: today) == 1)
    }

    @Test func streakStandsUntilTodayIsOver() {
        #expect(DhikrStats.currentStreak(days("2026-12-16", "2026-12-17"), today: today) == 2)
    }

    @Test func aMissedDayEndsTheStreak() {
        #expect(DhikrStats.currentStreak(days("2026-12-15", "2026-12-16"), today: today) == 0)
        #expect(DhikrStats.currentStreak([], today: today) == 0)
    }

    @Test func longestStreakIsTheLongestRun() {
        #expect(DhikrStats.longestStreak([]) == 0)
        #expect(DhikrStats.longestStreak(days("2026-12-18")) == 1)
        #expect(DhikrStats.longestStreak(days("2026-11-30", "2026-12-01", "2026-12-02", "2026-12-03",
                                              "2026-12-16", "2026-12-17")) == 4)
        #expect(DhikrStats.longestStreak(days("2026-11-30", "2026-12-16", "2026-12-17")) == 2)
    }

    @Test func allWirdsCompletedCountsOnlyTheWirdsOfThatDay() {
        var kept = days("2026-12-14", "2026-12-15", "2026-12-16", "2026-12-17", "2026-12-18")   // a wird was completed
        kept = DhikrStats.keepCompleted(kept, days("2026-12-14", "2026-12-16", "2026-12-17", "2026-12-18"),
                                        added: day("2026-11-01"))                               // not on the 15th
        kept = DhikrStats.keepCompleted(kept, days("2026-12-17"), added: day("2026-12-17"))     // added on the 17th, not done today
        #expect(kept == days("2026-12-14", "2026-12-16", "2026-12-17"))
        #expect(DhikrStats.currentStreak(kept, today: today) == 2)
        kept = DhikrStats.keepCompleted(kept, [], added: today)               // a new wird doesn't break the days before it
        #expect(DhikrStats.currentStreak(kept, today: today) == 2)
        kept = DhikrStats.keepCompleted(kept, [], added: day("2026-11-01"))   // an old one never completed does
        #expect(DhikrStats.currentStreak(kept, today: today) == 0)
    }

    // MARK: Charts

    @Test func dayPagesFollowEachOther() {
        #expect(DhikrStats.dayStarts(today, page: 0).map(\.key) == [
            "2026-12-12", "2026-12-13", "2026-12-14", "2026-12-15", "2026-12-16", "2026-12-17", "2026-12-18", "2026-12-19"])
        #expect(DhikrStats.dayStarts(today, page: 1).first?.key == "2026-12-05")
        #expect(DhikrStats.dayStarts(today, page: 1).last?.key == "2026-12-12")
    }

    @Test func weeksStartOnFriday() {
        #expect(DhikrStats.weekStarts(today, page: 0).map(\.key) == [   // a Friday starts its own week
            "2026-11-06", "2026-11-13", "2026-11-20", "2026-11-27", "2026-12-04", "2026-12-11", "2026-12-18", "2026-12-25"])
        #expect(DhikrStats.weekStarts(day("2026-12-17"), page: 0)[DhikrStats.bars - 1].key == "2026-12-11")   // a Thursday ends it
        #expect(DhikrStats.weekStarts(today, page: 0).first == DhikrStats.weekStarts(today, page: 1).last)
        #expect(DhikrStats.weekStarts(day("2026-12-15"), page: 3).allSatisfy { $0.weekday == 6 })
    }

    @Test func monthsStartOnTheFirst() {
        #expect(DhikrStats.monthStarts(today, page: 0).map(\.key) == [
            "2026-06-01", "2026-07-01", "2026-08-01", "2026-09-01", "2026-10-01", "2026-11-01", "2026-12-01", "2027-01-01"])
        #expect(DhikrStats.monthStarts(today, page: 1).map(\.key) == [
            "2025-11-01", "2025-12-01", "2026-01-01", "2026-02-01", "2026-03-01", "2026-04-01", "2026-05-01", "2026-06-01"])
        // From the 31st, a short month is not skipped.
        #expect(DhikrStats.monthStarts(day("2026-08-31"), page: 0)[1].key == "2026-03-01")
        #expect(DhikrStats.yearStart(today).key == "2026-01-01")
    }

    @Test func hijriMonthsStartOnTheFirstAndFollowTheOffset() {
        for offset in -2...2 {
            for page in 0..<3 {
                let starts = DhikrStats.hijriMonthStarts(today, offset: offset, page: page)
                #expect(starts.count == DhikrStats.bars + 1)
                #expect(starts.allSatisfy { DhikrStats.hijri($0, offset: offset).day == 1 })
                for (start, next) in zip(starts, starts.dropFirst()) {
                    #expect((29...30).contains(next.number - start.number))
                }
                #expect(DhikrStats.hijriMonthStarts(today, offset: offset, page: page + 1).last == starts.first)
            }
            let latest = DhikrStats.hijriMonthStarts(today, offset: offset, page: 0)
            #expect(latest[DhikrStats.bars - 1] <= today && today < latest[DhikrStats.bars])
            let year = DhikrStats.hijriYearStart(today, offset: offset)
            #expect(DhikrStats.hijri(year, offset: offset).day == 1 && DhikrStats.hijri(year, offset: offset).month == 1)
            #expect(year <= today)
        }
    }

    // MARK: Counts

    @Test func everyDayFallsInOneBar() {
        let daily = counted(["2026-12-11": 1, "2026-12-12": 10, "2026-12-17": 20, "2026-12-18": 5])
        #expect(DhikrStats.sums(daily, starts: DhikrStats.dayStarts(today, page: 0)) == [10, 0, 0, 0, 0, 20, 5])
        #expect(DhikrStats.sums(daily, starts: DhikrStats.dayStarts(today, page: 1)) == [0, 0, 0, 0, 0, 0, 1])
        #expect(DhikrStats.sums(daily, starts: DhikrStats.weekStarts(today, page: 0)) == [0, 0, 0, 0, 0, 31, 5])
        #expect(DhikrStats.sums(daily, starts: DhikrStats.monthStarts(today, page: 0)) == [0, 0, 0, 0, 0, 0, 36])
        #expect(DhikrStats.sum(daily, from: day("2026-12-12")) == 35)
    }

    @Test func bestDayIsTheLatestBiggest() {
        let best = DhikrStats.bestDay(counted(["2026-12-01": 50, "2026-12-10": 99, "2026-12-17": 99, "2026-12-18": 3]))
        #expect(best == DayCount(day: day("2026-12-17"), count: 99))
        #expect(DhikrStats.bestDay([]) == nil)
        #expect(DhikrStats.bestDay(counted(["2026-12-18": 0])) == nil)   // counted, then reset
    }

    @Test func averageSkipsTheDaysWithoutACount() {
        #expect(DhikrStats.average([]) == 0)
        #expect(DhikrStats.average(counted(["2026-12-18": 0])) == 0)
        #expect(DhikrStats.average(counted(["2026-12-10": 1, "2026-12-11": 0, "2026-12-18": 100])) == 51)   // 50.5
    }

    @Test func weekdaySumsAddTheSameWeekday() {
        let daily = counted(["2026-12-11": 10, "2026-12-17": 7, "2026-12-18": 5])
        let sums = DhikrStats.weekdaySums(daily)
        #expect(sums[6] == 15 && sums[5] == 7 && sums[1] == 0)
        let best = DhikrStats.bestWeekday(daily)
        #expect(best.weekday == 6 && best.count == 15)
    }

    @Test func milestonesAreRoundAndAboveTheTotal() {
        #expect(DhikrStats.nextMilestone(0) == 100)
        #expect(DhikrStats.nextMilestone(100) == 250)
        #expect(DhikrStats.nextMilestone(499) == 500)
        #expect(DhikrStats.nextMilestone(48_750) == 50_000)
        #expect(DhikrStats.nextMilestone(999_999) == 1_000_000)
        #expect(DhikrStats.nextMilestone(500_000_000) == 1_000_000_000)
        #expect(DhikrStats.nextMilestone(2_147_483_647) == nil)
    }

    // MARK: Names

    @Test func namesInBothLanguages() {
        let english = StatsNames(language: .english, hijriOffset: 0)
        let arabic = StatsNames(language: .arabic, hijriOffset: 0)
        #expect(english.date(today) == "18 Dec 2026")
        #expect(arabic.date(today) == "18 ديسمبر 2026")
        #expect(english.weekday(today) == "Fri" && english.fullWeekday(6) == "Friday")
        #expect(arabic.weekday(today) == "الجمعة" && arabic.fullWeekday(6) == "الجمعة")
        #expect(english.dayAndMonth(today) == "18/12")
        #expect(english.month(today, hijri: false) == "Dec")
        #expect(english.month(today, hijri: false, withYear: true) == "Dec 2026")
        #expect(english.month(today, hijri: true) == HijriDate.englishMonthNames[6])   // Rajab 1448
        #expect(arabic.month(today, hijri: true, withYear: true) == "\(HijriDate.arabicMonthNames[6]) 1448")
    }

    @Test func arabicPluralsFollowTheNumber() {
        func form(_ count: Int) -> PluralForm { .of(count, .arabic) }
        #expect(form(1) == .one && form(2) == .two)
        #expect(form(3) == .few && form(10) == .few && form(103) == .few)
        #expect(form(11) == .many && form(99) == .many && form(111) == .many)
        #expect(form(100) == .other && form(101) == .other && form(102) == .other)
        #expect(PluralForm.of(1, .english) == .one)
        #expect(PluralForm.of(2, .english) == .other && PluralForm.of(0, .english) == .other)
    }
}

/// What the statistics read from the database.
struct StatsStoreTests {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func day(_ key: String) -> StatsDay { StatsDay(key: key)! }

    @Test func dailyCountsAddUpEveryDhikrPerDay() throws {
        let store = DhikrStore(database: try AppDatabase.inMemory())
        let a = try store.add(name: "A", loopSize: 33, initialTotal: 0)
        let b = try store.add(name: "B", loopSize: 33, initialTotal: 0)
        try store.applyDelta(3, to: a.id, day: "2026-12-01")
        try store.applyDelta(4, to: b.id, day: "2026-12-01")
        try store.applyDelta(9, to: a.id, day: "2026-12-05")
        try store.applyDelta(1, to: a.id, day: "2026-12-08")   // the phone's date was ahead: not shown
        let today = day("2026-12-07")
        #expect(try store.dailyCounts(upTo: today) == [DayCount(day: day("2026-12-01"), count: 7),
                                                       DayCount(day: day("2026-12-05"), count: 9)])
        #expect(try store.dailyCounts(of: b.id, upTo: today) == [DayCount(day: day("2026-12-01"), count: 4)])
        #expect(try store.dailyCounts(of: 99, upTo: today).isEmpty)
    }

    @Test func resetAllKeepsEarlierDaysOnTheCharts() throws {
        let store = DhikrStore(database: try AppDatabase.inMemory())
        let a = try store.add(name: "A", loopSize: 33, initialTotal: 0)
        try store.applyDelta(3, to: a.id, day: "2026-12-01")
        try store.applyDelta(4, to: a.id, day: "2026-12-02")
        try store.resetAll(day: "2026-12-02")
        #expect(try store.grandTotal() == 0)
        #expect(try store.dailyCounts(upTo: day("2026-12-02")).map(\.count) == [3, 0])
    }

    /// The update moves the daily counts to a table without the link that deleted them with their
    /// dhikr: every row an older version saved must still be there, and a delete must keep them.
    @Test func upgradeKeepsEveryDailyCount() throws {
        let database = try AppDatabase.upgraded(from: "v3", filledWith: """
            INSERT INTO dhikr (id, name, total, loopSize, position) VALUES (1, 'A', 12, 33, 0), (2, 'B', 5, 33, 1);
            INSERT INTO dailyCount (dhikrId, day, count) VALUES (1, '2026-11-30', 7), (1, '2026-12-01', 5), (2, '2026-12-01', 5);
            """)
        let store = DhikrStore(database: database)
        let today = day("2026-12-01")
        #expect(try store.dailyCounts(upTo: today).map(\.count) == [7, 10])
        #expect(try store.todayCount(id: 1, day: "2026-12-01") == 5)
        try store.delete(id: 2)
        #expect(try store.dailyCounts(upTo: today).map(\.count) == [7, 10])
        // Counting still works on the new table.
        try store.applyDelta(1, to: 1, day: "2026-12-01")
        #expect(try store.counts(of: 1, day: "2026-12-01") == CountSnapshot(total: 13, today: 6))
    }

    @Test func aCountResetToZeroStillCountsForTheStreak() throws {
        let database = try AppDatabase.inMemory()
        let store = DhikrStore(database: database)
        let a = try store.add(name: "A", loopSize: 33, initialTotal: 0)
        try store.applyDelta(3, to: a.id, day: "2026-12-07")
        try store.applyDelta(1, to: a.id, day: "2026-12-08")
        try store.applyDelta(-1, to: a.id, day: "2026-12-08")
        let data = try StatsPageData.load(store, WirdStore(database: database), today: day("2026-12-08"))
        #expect(DhikrStats.currentStreak(data.activeDays, today: data.today) == 2)
        #expect(data.total == 3)
    }

    @Test func thePageListsTheBiggestFirstAndCountsDeletedAdhkar() throws {
        let database = try AppDatabase.inMemory()
        let store = DhikrStore(database: database)
        let a = try store.add(name: "A", loopSize: 33, initialTotal: 0)
        let b = try store.add(name: "B", loopSize: 33, initialTotal: 0)
        let gone = try store.add(name: "Gone", loopSize: 33, initialTotal: 0)
        try store.applyDelta(3, to: a.id, day: "2026-12-07")
        try store.applyDelta(8, to: b.id, day: "2026-12-08")
        try store.applyDelta(5, to: gone.id, day: "2026-12-08")
        try store.delete(id: gone.id)
        let data = try StatsPageData.load(store, WirdStore(database: database), today: day("2026-12-08"))
        #expect(data.azkar.map(\.name) == ["B", "A"])
        #expect(data.total == 11)                              // the list's totals
        #expect(data.daily.map(\.count) == [3, 13])            // those taps were made
        #expect(data.wirds.isEmpty && data.wirdDaily.isEmpty)
    }

    @Test func theWirdSideCountsCompletedDays() throws {
        let database = try AppDatabase.inMemory()
        let wirds = WirdStore(database: database)
        let added = day("2026-12-01").date   // noon
        let a = try wirds.add(NewWird(name: "A", items: [WirdDraft(body: "x", target: 1)]), now: added)
        let b = try wirds.add(NewWird(name: "B", items: [WirdDraft(body: "x", target: 2)]), now: added)
        for key in ["2026-12-06", "2026-12-07", "2026-12-08"] {
            #expect(try wirds.tapFromWidget(a, day: key, now: now) == .wirdFinished)
        }
        for key in ["2026-12-07", "2026-12-07", "2026-12-08"] { try wirds.tapFromWidget(b, day: key, now: now) }

        let today = day("2026-12-08")
        var data = try StatsPageData.load(DhikrStore(database: database), wirds, today: today)
        #expect(data.wirds.map(\.name) == ["A", "B"])
        #expect(data.wirds.map(\.completed.count) == [3, 1])
        #expect(data.wirdDaily.map(\.count) == [1, 2, 1])
        #expect(data.wirdsDoneToday == 1)
        #expect(data.allWirdsStreak == 1)                      // both on the 7th; today is not over
        #expect(data.activeDays.count == 3)                    // a wird tap is dhikr too
        #expect(data.daily.isEmpty)

        try wirds.tapFromWidget(b, day: "2026-12-08", now: now)
        data = try StatsPageData.load(DhikrStore(database: database), wirds, today: today)
        #expect(data.allWirdsStreak == 2 && data.wirdsDoneToday == 2)

        // A deleted wird leaves the list; its completed days stay on the chart.
        try wirds.delete(id: b)
        data = try StatsPageData.load(DhikrStore(database: database), wirds, today: today)
        #expect(data.wirds.map(\.name) == ["A"])
        #expect(data.wirdDaily.map(\.count) == [1, 2, 2])
        #expect(data.allWirdsStreak == 3)
    }
}
