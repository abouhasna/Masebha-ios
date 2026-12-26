import Foundation
import WidgetKit

// Shared by the app and its widgets (both targets compile this folder).

/// What the widget and control buttons do (see WidgetIntents). iOS runs them in the widget
/// extension: a tap is saved in the shared database by the same code as the screens, then the
/// snapshot the widgets draw is rewritten. When the button's work ends, iOS redraws that widget by
/// itself (Apple: "Interactions with a toggle or button always guarantee a timeline reload").
nonisolated enum WidgetActions {
    /// +1 on a dhikr, or −1 (undo). Supporters only. An undo only removes a count made today.
    static func count(dhikr id: Int64, delta: Int) {
        run { database, day in
            let store = DhikrStore(database: database)
            if delta < 0, try store.todayCount(id: id, day: day) < -delta { return }
            try store.applyDelta(delta, to: id, day: day)
        }
        redrawOthers(of: WidgetKinds.dhikr)
    }

    /// Counts the wird's current zikr; a finished zikr moves the widget to the next one.
    static func count(wird id: Int64) {
        run { database, day in
            try WirdStore(database: database).tapFromWidget(id, day: day, now: Date())
        }
        redrawOthers(of: WidgetKinds.wird)
    }

    /// Opens the database only for this tap: iOS may pause the extension right after it, and a
    /// paused program must not hold the file.
    private static func run(_ change: (AppDatabase, String) throws -> Void) {
        guard var snapshot = WidgetStore.read(), snapshot.isSupporter else { return }
        let opened: AppDatabase?
        do { opened = try AppDatabase.openForWidgets(at: DatabaseFiles.sharedURL) } catch { return }
        guard let database = opened else {
            // After an update that moves the database or changes its tables: only the app does that.
            snapshot.needsApp = true
            WidgetStore.write(snapshot)
            return
        }
        defer { try? database.close() }
        let day = DayKey.today()
        try? change(database, day)
        // Rewritten even if the change failed (a dhikr deleted meanwhile): the widget then shows what is stored.
        if let counts = try? WidgetCounts(database, day: day) {
            snapshot.show(counts, day: day)
            WidgetStore.write(snapshot)
        }
    }

    /// iOS redraws only the widget that was tapped. The same dhikr can also be on another widget or
    /// in Control Center: those are redrawn too, but only if there are any, and without making the
    /// tap wait.
    private static func redrawOthers(of kind: String) {
        guard #available(iOS 18.0, *) else {
            WidgetCenter.shared.reloadTimelines(ofKind: kind)
            return
        }
        Task {
            let all = (try? await WidgetCenter.shared.currentConfigurations()) ?? []
            let widgets = all.filter { $0.kind == kind }.count
            // The controls count a dhikr.
            let controls = kind == WidgetKinds.dhikr
                ? ((try? await ControlCenter.shared.currentControls()) ?? []).count : 0
            guard widgets + controls > 1 else { return }
            if widgets > 0 { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
            if controls > 0 { ControlCenter.shared.reloadControls(ofKind: WidgetKinds.control) }
        }
    }
}

/// Every dhikr and wird of the lists with its progress on `day`, read from the database.
nonisolated struct WidgetCounts: Sendable {
    let adhkar: [WidgetSnapshot.Dhikr]
    let wirds: [WidgetSnapshot.Wird]

    init(_ database: AppDatabase, day: String) throws {
        let store = DhikrStore(database: database)
        let today = try store.counts(on: day)
        adhkar = try store.allDhikr().map { dhikr in
            WidgetSnapshot.Dhikr(id: dhikr.id, name: dhikr.name, loopSize: dhikr.loopSize, total: dhikr.total,
                                 today: today[dhikr.id] ?? 0)
        }
        let wirdStore = WirdStore(database: database)
        wirds = try wirdStore.summaries(day: day).map { summary in
            let progress = try wirdStore.widgetProgress(summary.id, day: day)
            return WidgetSnapshot.Wird(id: summary.id, name: summary.name, items: progress.items,
                                       inProgress: progress.inProgress)
        }
    }
}

nonisolated extension WidgetSnapshot {
    mutating func show(_ counts: WidgetCounts, day: String) {
        self.day = day
        adhkar = counts.adhkar
        wirds = counts.wirds
        needsApp = nil
    }
}

nonisolated extension WidgetSnapshot.Wird {
    /// One wird as its widget shows it: the zikr to count now is the first one still pending
    /// (the one a widget tap counts, see `WirdStore.tapFromWidget`).
    init(id: Int64, name: String, items: [WirdItem], inProgress: Bool) {
        let current = items.firstIndex { $0.status == .pending }.map { index in
            WidgetSnapshot.Item(index: index, body: items[index].body, count: items[index].count,
                                target: items[index].target)
        }
        let first = items.first.map { WidgetSnapshot.Item(index: 0, body: $0.body, count: 0, target: $0.target) }
        self.init(id: id, name: name, itemCount: items.count, finished: items.filter(\.isFinished).count,
                  current: current, inProgress: inProgress, first: first)
    }
}
