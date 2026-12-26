import SwiftUI
import WidgetKit

/// The widget extension (≈ the AppWidgetProvider receivers on Android). It draws the snapshot
/// (WidgetSnapshot), and its buttons count in the database shared with the app (WidgetActions).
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
