import AppIntents

// What the user picks when editing a widget or a control: a dhikr or a wird of their list,
// read from the snapshot the app wrote. Ids are the database ids.

nonisolated struct DhikrEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "widget.entity.dhikr"
    static let defaultQuery = DhikrQuery()

    let id: Int
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

nonisolated struct DhikrQuery: EntityQuery {
    func entities(for identifiers: [Int]) async throws -> [DhikrEntity] {
        all().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [DhikrEntity] {
        all()
    }

    func defaultResult() async -> DhikrEntity? {
        all().first
    }

    private func all() -> [DhikrEntity] {
        (WidgetStore.read()?.adhkar ?? []).map { DhikrEntity(id: Int($0.id), name: $0.name) }
    }
}

nonisolated struct WirdEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "widget.entity.wird"
    static let defaultQuery = WirdQuery()

    let id: Int
    let name: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)")
    }
}

nonisolated struct WirdQuery: EntityQuery {
    func entities(for identifiers: [Int]) async throws -> [WirdEntity] {
        all().filter { identifiers.contains($0.id) }
    }

    func suggestedEntities() async throws -> [WirdEntity] {
        all()
    }

    func defaultResult() async -> WirdEntity? {
        all().first
    }

    private func all() -> [WirdEntity] {
        (WidgetStore.read()?.wirds ?? []).map { WirdEntity(id: Int($0.id), name: $0.name) }
    }
}

/// Edit widget → which dhikr (the first of the list until one is chosen).
nonisolated struct SelectDhikrIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "widget.config.dhikr"

    @Parameter(title: "widget.entity.dhikr")
    var dhikr: DhikrEntity?

    init() {}
}

/// Edit widget → which wird (the first of the list until one is chosen).
nonisolated struct SelectWirdIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "widget.config.wird"

    @Parameter(title: "widget.entity.wird")
    var wird: WirdEntity?

    init() {}
}

/// The control's dhikr (Control Center, Lock Screen, Action Button).
@available(iOS 18.0, *)
nonisolated struct SelectDhikrControlIntent: ControlConfigurationIntent {
    static let title: LocalizedStringResource = "widget.config.dhikr"

    @Parameter(title: "widget.entity.dhikr")
    var dhikr: DhikrEntity?

    init() {}

    func perform() async throws -> some IntentResult {
        .result()
    }
}

/// The widget buttons' intents run in the app (see WidgetIntents): the app's `WidgetActions`
/// does the counting. This empty stand-in only lets them build in the widget extension.
enum WidgetActions {
    static func count(dhikr id: Int64, delta: Int) {}
    static func count(wird id: Int64) {}
}
