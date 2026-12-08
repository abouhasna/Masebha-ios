import SwiftUI
import WidgetKit

/// The widget extension (≈ the AppWidgetProvider receivers on Android). It only draws: what it
/// shows comes from the snapshot the app writes, and its buttons run in the app.
@main
struct MasebhaWidgetsBundle: WidgetBundle {
    var body: some Widget {
        DhikrWidget()
        WirdWidget()
        if #available(iOS 18.0, *) {
            DhikrControl()
        }
    }
}
