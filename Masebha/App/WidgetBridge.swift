import Foundation
import WidgetKit

/// Writes what the widgets show (`WidgetSnapshot`, in the App Group folder) and asks iOS to redraw
/// them when it changed (≈ AppWidgetManager.updateAppWidget on Android).
///
/// Called when the app goes to the background (so every change made in the app reaches the
/// widgets: counts, names, theme, language), and when support starts or ends. The widget buttons
/// do not come here: they count inside the widget extension (WidgetActions).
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
        let counts = try WidgetCounts(environment.database, day: day)
        return WidgetSnapshot(
            day: day, isSupporter: environment.entitlements.isSupporter,
            language: environment.settings.language.rawValue,
            colors: .init(background: palette.counterBackground, text: palette.counterText, ring: palette.ring),
            adhkar: counts.adhkar, wirds: counts.wirds)
    }
}
