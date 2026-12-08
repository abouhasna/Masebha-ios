import Foundation
import Testing
@testable import Masebha

/// The Statistics tab's periods and sums, and the data behind the widgets.
struct StatsPeriodsTests {
    private let utc = TimeZone(identifier: "UTC")!

    /// Noon UTC on a Gregorian day.
    private func date(_ year: Int, _ month: Int, _ day: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        return calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12))!
    }

    @Test func lastSevenDaysEndWithToday() {
        let bars = StatsPeriods.days(today: date(2026, 12, 8), timeZone: utc, language: .english, todayLabel: "Today")
        #expect(bars.map(\.start) == ["2026-12-02", "2026-12-03", "2026-12-04", "2026-12-05",
                                      "2026-12-06", "2026-12-07", "2026-12-08"])
        #expect(bars.first?.label == "Wed")
        #expect(bars.last?.label == "Today")
    }

    @Test func weeksStartOnFriday() {
        // 2026-12-08 is a Tuesday: this week started on Friday 2026-12-04.
        let bars = StatsPeriods.weeks(today: date(2026, 12, 8), timeZone: utc, weekLabel: { "W\($0)" },
                                      thisWeekLabel: "This week")
        #expect(bars.map(\.start) == ["2026-10-23", "2026-10-30", "2026-11-06", "2026-11-13",
                                      "2026-11-20", "2026-11-27", "2026-12-04"])
        #expect(bars.map(\.label) == ["W1", "W2", "W3", "W4", "W5", "W6", "This week"])
        // On a Friday, the week starts that day.
        let friday = StatsPeriods.weeks(today: date(2026, 12, 4), timeZone: utc, weekLabel: { "W\($0)" },
                                        thisWeekLabel: "This week")
        #expect(friday.last?.start == "2026-12-04")
    }

    @Test func gregorianMonthsAndYearStart() {
        let months = StatsPeriods.gregorianMonths(today: date(2026, 12, 8), timeZone: utc, language: .english)
        #expect(months.bars.map(\.start) == ["2026-06-01", "2026-07-01", "2026-08-01", "2026-09-01",
                                             "2026-10-01", "2026-11-01", "2026-12-01"])
        #expect(months.bars.map(\.label) == ["Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"])
        #expect(months.yearStart == "2026-01-01")
        #expect(months.year == 2026)
    }

    @Test func hijriMonthsFollowTheOffset() {
        // 2026-03-04 is in the middle of Ramadan 1447 (Umm al-Qura).
        let today = date(2026, 3, 4)
        let plain = StatsPeriods.hijriMonths(today: today, timeZone: utc, offsetDays: 0, language: .english)
        #expect(plain.bars.count == 7)
        #expect(plain.bars.last?.label == HijriDate.englishMonthNames[8])
        #expect(plain.year == 1447)
        #expect(zip(plain.bars, plain.bars.dropFirst()).allSatisfy { $0.start < $1.start })
        #expect(plain.bars.last!.start <= "2026-03-04")
        #expect(plain.yearStart < plain.bars.last!.start)

        // A +1 day offset makes every Hijri month start one Gregorian day earlier.
        let shifted = StatsPeriods.hijriMonths(today: today, timeZone: utc, offsetDays: 1, language: .english)
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = utc
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = utc
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        for (a, b) in zip(plain.bars, shifted.bars) {
            let dayBefore = calendar.date(byAdding: .day, value: -1, to: formatter.date(from: a.start)!)!
            #expect(b.start == formatter.string(from: dayBefore))
        }
    }

    @Test func sumsGoToTheirBarAndSkipOlderDays() {
        let daily = ["2026-11-20": 100, "2026-12-01": 5, "2026-12-03": 1, "2026-12-04": 3, "2026-12-07": 2]
        let starts = ["2026-12-01", "2026-12-04", "2026-12-07"]
        #expect(StatsPeriods.sums(daily, starts: starts) == [6, 3, 2])
        #expect(StatsPeriods.total(daily, from: "2026-12-04") == 5)
        #expect(StatsPeriods.sums([:], starts: starts) == [0, 0, 0])
    }
}

struct StatsStoreTests {
    @Test func dailySumsAddUpEveryDhikrPerDay() throws {
        let store = DhikrStore(database: try AppDatabase.inMemory())
        let a = try store.add(name: "A", loopSize: 33, initialTotal: 0)
        let b = try store.add(name: "B", loopSize: 33, initialTotal: 0)
        try store.applyDelta(3, to: a.id, day: "2026-12-01")
        try store.applyDelta(4, to: b.id, day: "2026-12-01")
        try store.applyDelta(9, to: a.id, day: "2026-12-05")
        try store.applyDelta(1, to: a.id, day: "2026-11-30")   // before the range
        #expect(try store.dailySums(from: "2026-12-01", to: "2026-12-07") == ["2026-12-01": 7, "2026-12-05": 9])
    }

    @Test func resetAllKeepsEarlierDaysOnTheCharts() throws {
        let store = DhikrStore(database: try AppDatabase.inMemory())
        let a = try store.add(name: "A", loopSize: 33, initialTotal: 0)
        try store.applyDelta(3, to: a.id, day: "2026-12-01")
        try store.applyDelta(4, to: a.id, day: "2026-12-02")
        try store.resetAll(day: "2026-12-02")
        #expect(try store.grandTotal() == 0)
        #expect(try store.dailySums(from: "2026-12-01", to: "2026-12-02") == ["2026-12-01": 3, "2026-12-02": 0])
    }

    /// The update moves the daily counts to a table without the link that deleted them with their
    /// dhikr: every row an older version saved must still be there, and a delete must keep them.
    @Test func upgradeKeepsEveryDailyCount() throws {
        let database = try AppDatabase.upgraded(from: "v3", filledWith: """
            INSERT INTO dhikr (id, name, total, loopSize, position) VALUES (1, 'A', 12, 33, 0), (2, 'B', 5, 33, 1);
            INSERT INTO dailyCount (dhikrId, day, count) VALUES (1, '2026-11-30', 7), (1, '2026-12-01', 5), (2, '2026-12-01', 5);
            """)
        let store = DhikrStore(database: database)
        #expect(try store.dailySums(from: "2026-11-01", to: "2026-12-31") == ["2026-11-30": 7, "2026-12-01": 10])
        #expect(try store.todayCount(id: 1, day: "2026-12-01") == 5)
        try store.delete(id: 2)
        #expect(try store.dailySums(from: "2026-12-01", to: "2026-12-01") == ["2026-12-01": 10])
        // Counting still works on the new table.
        try store.applyDelta(1, to: 1, day: "2026-12-01")
        #expect(try store.counts(of: 1, day: "2026-12-01") == CountSnapshot(total: 13, today: 6))
    }
}

struct WidgetDataTests {
    private let day = "2026-12-08"
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func snapshot() -> WidgetSnapshot {
        let item = WidgetSnapshot.Item(index: 1, body: "Second", count: 2, target: 3)
        let first = WidgetSnapshot.Item(index: 0, body: "First", count: 0, target: 1)
        return WidgetSnapshot(
            day: day, isSupporter: true, language: "ar",
            colors: .init(background: 0xFF20_2020, text: 0xFFFF_FFFF, ring: 0xFF00_9736),
            adhkar: [.init(id: 4, name: "A", loopSize: 33, total: 100, today: 40)],
            wirds: [.init(id: 7, name: "Morning", itemCount: 2, finished: 1, current: item, inProgress: true, first: first),
                    .init(id: 8, name: "Evening", itemCount: 2, finished: 1, current: item, inProgress: false, first: first)])
    }

    @Test func aNewDayStartsTodaysCountAtZero() {
        let saved = snapshot()
        #expect(saved.dhikr(4, on: day)?.today == 40)
        #expect(saved.dhikr(4, on: "2026-12-09")?.today == 0)
        #expect(saved.dhikr(4, on: "2026-12-09")?.total == 100)
        #expect(saved.dhikr(5, on: day) == nil)
    }

    @Test func aNewDayRestartsAWirdUnlessLeftUnfinished() {
        let saved = snapshot()
        // Left unfinished: the next day continues it (the app's "Continue").
        #expect(saved.wird(7, on: "2026-12-09")?.current?.body == "Second")
        #expect(saved.wird(7, on: "2026-12-09")?.finished == 1)
        // Otherwise the next day starts again from the first zikr.
        #expect(saved.wird(8, on: "2026-12-09")?.current?.body == "First")
        #expect(saved.wird(8, on: "2026-12-09")?.finished == 0)
        #expect(saved.wird(8, on: day)?.current?.body == "Second")
    }

    @Test func loopProgressFillsTheRingOnceAPerLoop() {
        func progress(_ today: Int) -> Double {
            WidgetSnapshot.Dhikr(id: 1, name: "A", loopSize: 33, total: 0, today: today).loopProgress
        }
        #expect(progress(0) == 0)
        #expect(progress(11) == 1.0 / 3.0)
        #expect(progress(33) == 1)   // a full ring when a loop completes
        #expect(progress(34) == 1.0 / 33.0)
    }

    @Test func snapshotSurvivesTheFile() throws {
        let saved = snapshot()
        let data = try JSONEncoder().encode(saved)
        #expect(try JSONDecoder().decode(WidgetSnapshot.self, from: data) == saved)
    }

    @Test func widgetLinksOpenTheRightScreen() {
        #expect(WidgetLinks.destination(of: WidgetLinks.dhikr(12)) == .dhikr(12))
        #expect(WidgetLinks.destination(of: WidgetLinks.wird(3)) == .wird(3))
        #expect(WidgetLinks.destination(of: WidgetLinks.support) == .support)
        #expect(WidgetLinks.destination(of: URL(string: "https://tanfaa.com/dhikr/12")!) == nil)
        #expect(WidgetLinks.destination(of: URL(string: "tanfaa-tasbeeh://dhikr/abc")!) == nil)
        #expect(WidgetLinks.destination(of: URL(string: "tanfaa-tasbeeh://other/1")!) == nil)
    }

    // MARK: The wird widget's taps (WirdStore)

    private func makeWird(_ targets: [Int] = [2, 1]) throws -> (WirdStore, Int64) {
        let store = WirdStore(database: try AppDatabase.inMemory())
        let id = try store.add(NewWird(name: "Morning", items: targets.enumerated().map {
            WirdDraft(body: "Zikr \($0.offset)", target: $0.element)
        }), now: now)
        return (store, id)
    }

    @Test func widgetTapsCountAndMoveToTheNextZikr() throws {
        let (store, id) = try makeWird()
        #expect(try store.tapFromWidget(id, day: day, now: now) == .counted)
        #expect(try store.tapFromWidget(id, day: day, now: now) == .itemFinished)
        var shown = try store.widgetProgress(id, day: day)
        var wird = WidgetBridge.wird(id: id, name: "Morning", items: shown.items, inProgress: shown.inProgress)
        #expect(wird.current?.body == "Zikr 1")
        #expect(wird.finished == 1)
        #expect(wird.inProgress)

        #expect(try store.tapFromWidget(id, day: day, now: now) == .wirdFinished)
        #expect(try store.tapFromWidget(id, day: day, now: now) == nil)   // done for today: nothing counted
        shown = try store.widgetProgress(id, day: day)
        wird = WidgetBridge.wird(id: id, name: "Morning", items: shown.items, inProgress: shown.inProgress)
        #expect(wird.current == nil)
        #expect(wird.finished == 2)
        #expect(!wird.inProgress)
        #expect(try store.summaries(day: day).first?.state == .done)
    }

    @Test func aWidgetTapContinuesAnUnfinishedDay() throws {
        let (store, id) = try makeWird()
        try store.tapFromWidget(id, day: "2026-12-07", now: now)
        // Not opened yet today: the widget already shows yesterday's progress, as "Continue" would.
        let shown = try store.widgetProgress(id, day: day)
        #expect(shown.inProgress)
        #expect(shown.items.first?.count == 1)
        try store.tapFromWidget(id, day: day, now: now)
        #expect(try store.items(of: id).first?.status == .done)
    }

    @Test func aFinishedDayStartsFreshTheNextDay() throws {
        let (store, id) = try makeWird([1])
        try store.tapFromWidget(id, day: "2026-12-07", now: now)
        let shown = try store.widgetProgress(id, day: day)   // nothing written
        #expect(!shown.inProgress)
        #expect(shown.items.first?.count == 0)
        #expect(shown.items.first?.status == .pending)
        #expect(try store.items(of: id).first?.status == .done)   // still yesterday's, until opened
        #expect(try store.tapFromWidget(id, day: day, now: now) == .wirdFinished)
    }

    @MainActor
    @Test func snapshotOfTheAppFollowsSupportAndTheme() throws {
        let defaults = UserDefaults(suiteName: "widgets-\(UUID().uuidString)")!
        let environment = AppEnvironment(settings: AppSettings(defaults: defaults), entitlements: Entitlements(defaults: defaults),
                                         database: try AppDatabase.inMemory())
        let dhikr = try environment.store.add(name: "A", loopSize: 33, initialTotal: 10)
        try environment.store.applyDelta(3, to: dhikr.id, day: day)

        var saved = try WidgetBridge.snapshot(of: environment, day: day)
        #expect(!saved.isSupporter)
        #expect(saved.adhkar.map(\.today) == [3])
        #expect(saved.adhkar.map(\.total) == [13])
        #expect(saved.colors.background == environment.palette.counterBackground)

        environment.entitlements.debugSupporter = true
        saved = try WidgetBridge.snapshot(of: environment, day: day)
        #expect(saved.isSupporter)
        #expect(saved.day == day)
    }
}
