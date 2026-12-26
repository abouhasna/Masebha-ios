import AppIntents

// Shared by the app and its widgets (both targets compile this folder).
//
// The widgets' buttons: plain AppIntents, which iOS runs inside the widget extension (Apple: "By
// default, the system runs the app intent in the same process as the widget extension"). A tap is
// counted right there, in the database shared with the app, by the same code as a tap in the app
// (`WidgetActions`).
//
// They used to be LiveActivityIntents, which iOS runs in the app: each tap waited for the whole app
// to start in the background, and iOS kept the button busy for seconds. Never go back to that.
//
// Intents are plain structs, as in Apple's templates: a type that adopts a Sendable protocol (every
// AppIntent does) is not put on the main actor by the "MainActor by default" setting (SE-0466).
// Writing `nonisolated struct` here is refused by the compiler because of the @Parameter properties.

/// Adds `delta` (+1, or −1 for undo) to a dhikr, from a widget or a control.
struct CountDhikrIntent: AppIntent {
    static let title: LocalizedStringResource = "widget.intent.count"
    static let isDiscoverable = false

    @Parameter(title: "widget.entity.dhikr")
    var dhikrID: Int

    @Parameter(title: "widget.intent.delta", default: 1)
    var delta: Int

    init() {}

    @available(iOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { [.widgetKitExtension] }

    init(dhikrID: Int64, delta: Int = 1) {
        self.dhikrID = Int(dhikrID)
        self.delta = delta
    }

    func perform() async throws -> some IntentResult {
        WidgetActions.count(dhikr: Int64(dhikrID), delta: delta)
        return .result()
    }
}

/// Counts the wird's current zikr, from the wird widget.
struct CountWirdIntent: AppIntent {
    static let title: LocalizedStringResource = "widget.intent.count_wird"
    static let isDiscoverable = false

    @Parameter(title: "widget.entity.wird")
    var wirdID: Int

    init() {}

    @available(iOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { [.widgetKitExtension] }

    init(wirdID: Int64) {
        self.wirdID = Int(wirdID)
    }

    func perform() async throws -> some IntentResult {
        WidgetActions.count(wird: Int64(wirdID))
        return .result()
    }
}
