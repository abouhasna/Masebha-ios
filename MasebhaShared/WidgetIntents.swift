import AppIntents

// Shared by the app and its widgets (both targets compile this folder).
//
// The widgets' buttons. They adopt LiveActivityIntent, so iOS runs them in the app's own process
// (Apple: "If you adopt the LiveActivityIntent or AudioPlaybackIntent protocol, the system runs the
// app intent in the app's process"), even when the app is closed: a widget tap is counted by the
// same database code as a tap in the app. The app's `WidgetActions` does the work; the widget
// extension only has an empty stand-in, needed to build the buttons.
//
// Intents are plain structs, as in Apple's templates: a type that adopts a Sendable protocol (every
// AppIntent does) is not put on the main actor by the "MainActor by default" setting (SE-0466).
// Writing `nonisolated struct` here is refused by the compiler because of the @Parameter properties.

/// Adds `delta` (+1, or −1 for undo) to a dhikr, from a widget or a control.
struct CountDhikrIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "widget.intent.count"
    static let isDiscoverable = false

    @Parameter(title: "widget.entity.dhikr")
    var dhikrID: Int

    @Parameter(title: "widget.intent.delta", default: 1)
    var delta: Int

    init() {}

    init(dhikrID: Int64, delta: Int = 1) {
        self.dhikrID = Int(dhikrID)
        self.delta = delta
    }

    func perform() async throws -> some IntentResult {
        await WidgetActions.count(dhikr: Int64(dhikrID), delta: delta)
        return .result()
    }
}

/// Counts the wird's current zikr, from the wird widget.
struct CountWirdIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "widget.intent.count_wird"
    static let isDiscoverable = false

    @Parameter(title: "widget.entity.wird")
    var wirdID: Int

    init() {}

    init(wirdID: Int64) {
        self.wirdID = Int(wirdID)
    }

    func perform() async throws -> some IntentResult {
        await WidgetActions.count(wird: Int64(wirdID))
        return .result()
    }
}
