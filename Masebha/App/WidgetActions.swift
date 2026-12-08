import Foundation

/// What the widget and control buttons do (see `WidgetIntents`). iOS runs them in the app's
/// process, starting the app in the background if it was closed: they use the same services and
/// the same database code as the screens, and every count is saved before the widgets redraw.
enum WidgetActions {
    /// +1 on a dhikr, or −1 (undo). Supporters only. An undo only removes a count made today.
    static func count(dhikr id: Int64, delta: Int) {
        guard let environment = supporterEnvironment() else { return }
        let day = DayKey.today()
        if delta < 0 {
            let today = (try? environment.store.todayCount(id: id, day: day)) ?? 0
            guard today >= -delta else { return }
        }
        _ = try? environment.store.applyDelta(delta, to: id, day: day)
        WidgetBridge.update(environment, day: day)
    }

    /// Counts the wird's current zikr; a finished zikr moves the widget to the next one.
    static func count(wird id: Int64) {
        guard let environment = supporterEnvironment() else { return }
        let day = DayKey.today()
        _ = try? environment.wirdStore.tapFromWidget(id, day: day, now: Date())
        WidgetBridge.update(environment, day: day)
    }

    /// The app's services, if the user is a supporter. Otherwise nothing is counted, and the
    /// widgets are redrawn locked (support may have ended since they were drawn).
    private static func supporterEnvironment() -> AppEnvironment? {
        guard case .success(let environment) = AppStartup.shared else { return nil }
        guard environment.entitlements.isSupporter else {
            WidgetBridge.update(environment)
            return nil
        }
        return environment
    }
}
