import SwiftUI
import UIKit
import UserNotifications

/// Where a tapped notification or widget leads (≈ the extras of Android's intents). A wird
/// reminder sets `wirdToOpen`; the tabs switch to the right tab, which opens the screen and clears
/// the request. Works the same whether the app was running or launched by the tap.
@Observable
final class AppRouting {
    static let shared = AppRouting()

    var wirdToOpen: Int64?
    var dhikrToOpen: Int64?
    var openSupport = false

    /// A link from a widget (WidgetLinks): opens that dhikr, wird or the Support screen.
    func open(_ url: URL) {
        switch WidgetLinks.destination(of: url) {
        case .dhikr(let id)?: dhikrToOpen = id
        case .wird(let id)?: wirdToOpen = id
        case .support?: openSupport = true
        case nil: break
        }
    }
}

/// Receives notifications from iOS. It is the notification center's delegate from launch on
/// (AppDelegate), so a tap that launches the app is not missed.
///
/// Not tied to the main thread (iOS may call it from any thread): it answers iOS at once and hands
/// only the wird's number to the main thread.
nonisolated final class NotificationHandler: NSObject, UNUserNotificationCenterDelegate, Sendable {
    static let shared = NotificationHandler()

    /// A tap on a notification: a wird reminder opens its wird; the daily reminder just opens the app.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let value = response.notification.request.content.userInfo[ReminderScheduler.wirdKey]
        let wirdID = (value as? NSNumber)?.int64Value
        completionHandler()
        guard let wirdID else { return }
        Task { @MainActor in
            AppRouting.shared.wirdToOpen = wirdID
        }
    }

    /// While the app is open, a reminder still shows as a banner (as on Android).
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .list, .sound])
    }
}

/// The few things SwiftUI apps still do in an app delegate.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = NotificationHandler.shared
        if #unavailable(iOS 26.0) {
            // iOS 17 and 18 draw "Cancel" and "OK" in the color of the screen's buttons: white on most
            // themes, so "Cancel" was white on white. Black, as iOS 26 and later do by themselves.
            UIView.appearance(whenContainedInInstancesOf: [UIAlertController.self]).tintColor = .label
            // They also hide the tab bar's background on short pages: the gray tabs could not be seen
            // on the dark ones. Always drawn, as it already is on longer pages.
            let tabBar = UITabBarAppearance()
            tabBar.configureWithDefaultBackground()
            UITabBar.appearance().scrollEdgeAppearance = tabBar
        }
        return true
    }
}
