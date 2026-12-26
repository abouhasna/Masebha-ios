import SwiftUI
import WidgetKit
import AppIntents

/// A wird read and counted from the Home Screen: the zikr to say now, its count, and the wird's
/// progress. A tap on the zikr counts it; when it reaches its target the widget moves to the
/// next one, until the wird is done for the day. A tap on the title opens the wird.
/// The views are in MasebhaShared/WidgetViews.swift.
struct WirdWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: WidgetKinds.wird, intent: SelectWirdIntent.self, provider: WirdProvider()) { entry in
            WirdEntryView(entry: entry)
        }
        .configurationDisplayName("widget.wird.name")
        .description("widget.wird.description")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct WirdEntryView: View {
    let entry: WirdEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        WirdWidgetView(content: entry.content, look: entry.look, family: family)
    }
}

nonisolated struct WirdEntry: TimelineEntry {
    let date: Date
    let look: WidgetLook
    let content: WirdWidgetContent
}

nonisolated struct WirdProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> WirdEntry {
        sample(at: Date(), look: WidgetLook(nil))
    }

    func snapshot(for configuration: SelectWirdIntent, in context: Context) async -> WirdEntry {
        let entry = makeEntry(configuration, at: Date())
        if context.isPreview, case .wird = entry.content {
            return entry
        }
        return context.isPreview ? sample(at: entry.date, look: entry.look) : entry
    }

    func timeline(for configuration: SelectWirdIntent, in context: Context) async -> Timeline<WirdEntry> {
        let now = Date()
        let midnight = WidgetDates.nextMidnight(after: now)
        return Timeline(entries: [makeEntry(configuration, at: now), makeEntry(configuration, at: midnight)],
                        policy: .atEnd)
    }

    private func makeEntry(_ configuration: SelectWirdIntent, at date: Date) -> WirdEntry {
        let saved = WidgetStore.read()
        let look = WidgetLook(saved)
        guard let saved else { return WirdEntry(date: date, look: look, content: .empty) }
        guard saved.isSupporter else { return WirdEntry(date: date, look: look, content: .locked) }
        guard saved.needsApp != true else { return WirdEntry(date: date, look: look, content: .openApp) }
        let day = DayKey.of(date)
        let chosen = configuration.wird.flatMap { saved.wird(Int64($0.id), on: day) }
        guard let wird = chosen ?? saved.wirds.first.flatMap({ saved.wird($0.id, on: day) }) else {
            return WirdEntry(date: date, look: look, content: .empty)
        }
        return WirdEntry(date: date, look: look, content: .wird(wird))
    }

    private func sample(at date: Date, look: WidgetLook) -> WirdEntry {
        let item = WidgetSnapshot.Item(index: 2, body: look.tr("widget.sample.zikr"), count: 41, target: 100)
        let wird = WidgetSnapshot.Wird(id: 0, name: look.tr("widget.sample.wird"), itemCount: 9, finished: 2,
                                       current: item, inProgress: true, first: item)
        return WirdEntry(date: date, look: look, content: .wird(wird))
    }
}
