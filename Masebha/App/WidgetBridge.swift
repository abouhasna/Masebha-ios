import Foundation
import WidgetKit

/// Writes what the widgets show (`WidgetSnapshot`, in the App Group folder) and asks iOS to redraw
/// them when it changed (≈ AppWidgetManager.updateAppWidget on Android).
///
/// Called when the app goes to the background (so every change made in the app reaches the
/// widgets: counts, names, theme, language), when support starts or ends, and after every widget
/// button.
enum WidgetBridge {
    static func update(_ environment: AppEnvironment, day: String = DayKey.today()) {
        guard let fresh = try? snapshot(of: environment, day: day), WidgetStore.write(fresh) else { return }
        WidgetCenter.shared.reloadAllTimelines()
        if #available(iOS 18.0, *) {
            ControlCenter.shared.reloadAllControls()
        }
    }

    static func snapshot(of environment: AppEnvironment, day: String) throws -> WidgetSnapshot {
        let palette = environment.palette
        let todayCounts = try environment.store.counts(on: day)
        let adhkar = try environment.store.allDhikr().map { dhikr in
            WidgetSnapshot.Dhikr(id: dhikr.id, name: dhikr.name, loopSize: dhikr.loopSize, total: dhikr.total,
                                 today: todayCounts[dhikr.id] ?? 0)
        }
        var wirds: [WidgetSnapshot.Wird] = []
        for summary in try environment.wirdStore.summaries(day: day) {
            let progress = try environment.wirdStore.widgetProgress(summary.id, day: day)
            wirds.append(wird(id: summary.id, name: summary.name, items: progress.items, inProgress: progress.inProgress))
        }
        return WidgetSnapshot(
            day: day, isSupporter: environment.entitlements.isSupporter,
            language: environment.settings.language.rawValue,
            colors: .init(background: palette.counterBackground, text: palette.counterText, ring: palette.ring),
            adhkar: adhkar, wirds: wirds)
    }

    /// One wird as its widget shows it: the zikr to count now is the first one still pending
    /// (the one a widget tap counts, see `WirdStore.tapFromWidget`).
    nonisolated static func wird(id: Int64, name: String, items: [WirdItem], inProgress: Bool) -> WidgetSnapshot.Wird {
        let current = items.firstIndex { $0.status == .pending }.map { index in
            WidgetSnapshot.Item(index: index, body: items[index].body, count: items[index].count,
                                target: items[index].target)
        }
        let first = items.first.map { WidgetSnapshot.Item(index: 0, body: $0.body, count: 0, target: $0.target) }
        return WidgetSnapshot.Wird(id: id, name: name, itemCount: items.count,
                                   finished: items.filter(\.isFinished).count,
                                   current: current, inProgress: inProgress, first: first)
    }
}
