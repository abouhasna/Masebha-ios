import Foundation

// Shared by the app and its widgets (both targets compile this folder).

/// The widget kinds (the app asks iOS to refresh them by kind).
nonisolated enum WidgetKinds {
    static let dhikr = "tasbeeh.dhikr"
    static let wird = "tasbeeh.wird"
    static let control = "tasbeeh.control"
}

/// What the widgets show, in a small file in the App Group folder shared by the app and the
/// widgets. The app writes it (WidgetBridge); after a widget button, the widget extension writes
/// the new counts into it (WidgetActions). The counts always come from the database.
nonisolated struct WidgetSnapshot: Codable, Equatable, Sendable {
    /// The day ("yyyy-MM-dd") the counts below belong to.
    var day: String
    /// Widgets are a supporter feature; for everyone else they show how to unlock them.
    var isSupporter: Bool
    /// "ar" or "en", the app's language.
    var language: String
    var colors: Colors
    var adhkar: [Dhikr]
    var wirds: [Wird]
    /// Set by a widget button that could not count because the app has to be opened first (just
    /// after some updates). The app's next snapshot does not have it.
    var needsApp: Bool? = nil

    /// The theme's counter colors (0xAARRGGBB), so the widgets look like the counter screen.
    struct Colors: Codable, Equatable, Sendable {
        var background: UInt32
        var text: UInt32
        var ring: UInt32
    }

    struct Dhikr: Codable, Equatable, Sendable, Identifiable {
        var id: Int64
        var name: String
        var loopSize: Int
        var total: Int
        /// The count on `day`.
        var today: Int

        /// How far into the current loop today's count is (a full ring at each completed loop).
        var loopProgress: Double {
            guard loopSize > 0, today > 0 else { return 0 }
            let rest = today % loopSize
            return rest == 0 ? 1 : Double(rest) / Double(loopSize)
        }
    }

    struct Wird: Codable, Equatable, Sendable, Identifiable {
        var id: Int64
        var name: String
        var itemCount: Int
        /// Finished azkar on `day`.
        var finished: Int
        /// The zikr to count now; nil = the wird is done for `day`.
        var current: Item?
        /// Left unfinished: the next day continues it (the app's "Continue").
        var inProgress: Bool
        /// The first zikr, as a new day starts it.
        var first: Item?
    }

    struct Item: Codable, Equatable, Sendable {
        /// 0-based position in the wird.
        var index: Int
        var body: String
        var count: Int
        var target: Int
    }

    // MARK: As of a given day (a widget may be shown after midnight, before the app runs again)

    func dhikr(_ id: Int64, on today: String) -> Dhikr? {
        guard var dhikr = adhkar.first(where: { $0.id == id }) else { return nil }
        if today != day { dhikr.today = 0 }
        return dhikr
    }

    func wird(_ id: Int64, on today: String) -> Wird? {
        guard var wird = wirds.first(where: { $0.id == id }) else { return nil }
        if today != day && !wird.inProgress {   // a new day starts the wird again
            wird.finished = 0
            wird.current = wird.first
        }
        return wird
    }
}

/// The snapshot file in the App Group folder.
nonisolated enum WidgetStore {
    static let fileName = "widget-snapshot.json"

    /// The App Group shared by the app and the widgets ("AppGroup" in each Info.plist, set from the
    /// APP_GROUP_ID build setting).
    static var groupID: String? {
        Bundle.main.object(forInfoDictionaryKey: "AppGroup") as? String
    }

    /// The folder iOS shares between the app and the widgets. nil when this build has none.
    static var folder: URL? {
        guard let groupID, !groupID.isEmpty else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID)
    }

    static var fileURL: URL? { folder?.appendingPathComponent(fileName) }

    static func read() -> WidgetSnapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    }

    /// Writes the snapshot (in one go: a widget never reads half a file). Returns true when it
    /// changed, so iOS is asked to redraw the widgets only then.
    @discardableResult
    static func write(_ snapshot: WidgetSnapshot) -> Bool {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        guard let url = fileURL, let data = try? encoder.encode(snapshot) else { return false }
        if let old = try? Data(contentsOf: url), old == data { return false }
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }
}

/// Links from the widgets into the app (tanfaa-tasbeeh://dhikr/12, …/wird/3, …/support).
nonisolated enum WidgetLinks {
    static let scheme = "tanfaa-tasbeeh"

    enum Destination: Equatable, Sendable {
        case dhikr(Int64)
        case wird(Int64)
        case support
    }

    static func dhikr(_ id: Int64) -> URL { url("dhikr/\(id)") }
    static func wird(_ id: Int64) -> URL { url("wird/\(id)") }
    static var support: URL { url("support") }

    static func destination(of url: URL) -> Destination? {
        guard url.scheme == scheme, let host = url.host() else { return nil }
        let id = url.pathComponents.last.flatMap { Int64($0) }
        switch host {
        case "support": return .support
        case "dhikr": return id.map(Destination.dhikr)
        case "wird": return id.map(Destination.wird)
        default: return nil
        }
    }

    private static func url(_ path: String) -> URL {
        URL(string: "\(scheme)://\(path)") ?? URL(fileURLWithPath: "/")
    }
}
