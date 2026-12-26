import Foundation
import Testing
@testable import Masebha

/// The data behind the widgets.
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
        var wird = WidgetSnapshot.Wird(id: id, name: "Morning", items: shown.items, inProgress: shown.inProgress)
        #expect(wird.current?.body == "Zikr 1")
        #expect(wird.finished == 1)
        #expect(wird.inProgress)

        #expect(try store.tapFromWidget(id, day: day, now: now) == .wirdFinished)
        #expect(try store.tapFromWidget(id, day: day, now: now) == nil)   // done for today: nothing counted
        shown = try store.widgetProgress(id, day: day)
        wird = WidgetSnapshot.Wird(id: id, name: "Morning", items: shown.items, inProgress: shown.inProgress)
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

    /// What a widget tap writes: only the counts change, and "open the app" goes away.
    @Test func countsReplaceTheOldOnes() throws {
        let database = try AppDatabase.inMemory()
        let store = DhikrStore(database: database)
        let dhikr = try store.add(name: "A", loopSize: 33, initialTotal: 10)
        try store.applyDelta(3, to: dhikr.id, day: day)
        var shown = snapshot()
        shown.day = "2026-12-07"
        shown.needsApp = true
        shown.show(try WidgetCounts(database, day: day), day: day)
        #expect(shown.adhkar == [.init(id: dhikr.id, name: "A", loopSize: 33, total: 13, today: 3)])
        #expect(shown.wirds.isEmpty)
        #expect(shown.day == day && shown.needsApp == nil)
        #expect(shown.colors == snapshot().colors && shown.isSupporter && shown.language == "ar")
    }

    /// The file written by the previous version (without "needsApp") is still read.
    @Test func anOlderSnapshotIsStillRead() throws {
        let data = try JSONEncoder().encode(snapshot())
        #expect(!String(decoding: data, as: UTF8.self).contains("needsApp"))
        #expect(try JSONDecoder().decode(WidgetSnapshot.self, from: data).needsApp == nil)
    }
}
