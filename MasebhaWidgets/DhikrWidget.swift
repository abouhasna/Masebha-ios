import SwiftUI
import WidgetKit
import AppIntents

/// A dhikr counter on the Home Screen and the Lock Screen: a tap on the ring counts +1 (see
/// WidgetIntents), the medium size can undo; a tap elsewhere opens the dhikr.
/// The views are in MasebhaShared/WidgetViews.swift.
struct DhikrWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKinds.dhikr, intent: SelectDhikrIntent.self, provider: DhikrProvider()) { entry in
            DhikrEntryView(entry: entry)
        }
        .configurationDisplayName("widget.dhikr.name")
        .description("widget.dhikr.description")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct DhikrEntryView: View {
    let entry: DhikrEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        DhikrWidgetView(content: entry.content, look: entry.look, family: family)
    }
}

nonisolated struct DhikrEntry: TimelineEntry {
    let date: Date
    let look: WidgetLook
    let content: DhikrWidgetContent
}

nonisolated struct DhikrProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> DhikrEntry {
        sample(at: Date(), look: WidgetLook(nil))
    }

    func snapshot(for configuration: SelectDhikrIntent, in context: Context) async -> DhikrEntry {
        let entry = makeEntry(configuration, at: Date())
        if context.isPreview, case .dhikr = entry.content {
            return entry
        }
        // The widget gallery shows what the widget looks like, even before it is unlocked.
        return context.isPreview ? sample(at: entry.date, look: entry.look) : entry
    }

    func timeline(for configuration: SelectDhikrIntent, in context: Context) async -> Timeline<DhikrEntry> {
        let now = Date()
        let midnight = WidgetDates.nextMidnight(after: now)
        return Timeline(entries: [makeEntry(configuration, at: now), makeEntry(configuration, at: midnight)],
                        policy: .atEnd)
    }

    private func makeEntry(_ configuration: SelectDhikrIntent, at date: Date) -> DhikrEntry {
        let saved = WidgetStore.read()
        let look = WidgetLook(saved)
        guard let saved else { return DhikrEntry(date: date, look: look, content: .empty) }
        guard saved.isSupporter else { return DhikrEntry(date: date, look: look, content: .locked) }
        guard saved.needsApp != true else { return DhikrEntry(date: date, look: look, content: .openApp) }
        let day = DayKey.of(date)
        // The chosen dhikr; the first of the list if none was chosen or it was deleted.
        let chosen = configuration.dhikr.flatMap { saved.dhikr(Int64($0.id), on: day) }
        guard let dhikr = chosen ?? saved.adhkar.first.flatMap({ saved.dhikr($0.id, on: day) }) else {
            return DhikrEntry(date: date, look: look, content: .empty)
        }
        return DhikrEntry(date: date, look: look, content: .dhikr(dhikr))
    }

    private func sample(at date: Date, look: WidgetLook) -> DhikrEntry {
        let dhikr = WidgetSnapshot.Dhikr(id: 0, name: look.tr("seed.subhan_allah"), loopSize: 33, total: 1_254, today: 21)
        return DhikrEntry(date: date, look: look, content: .dhikr(dhikr))
    }
}

nonisolated enum WidgetDates {
    /// The next midnight: the widgets start a new day then (today's counts back to 0).
    static func nextMidnight(after date: Date) -> Date {
        Calendar.current.nextDate(after: date, matching: DateComponents(hour: 0, minute: 0, second: 0),
                                  matchingPolicy: .nextTime) ?? date.addingTimeInterval(3600)
    }
}
