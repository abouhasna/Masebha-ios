import SwiftUI
import UIKit
import UserNotifications

/// Where a tapped notification leads (≈ the `wird_id` extra of Android's reminder intent).
/// A wird reminder sets `wirdToOpen`; the tabs switch to the Wird tab, which opens that wird and
/// clears it. Works the same whether the app was running or launched by the tap.
@Observable
final class NotificationRouting {
    static let shared = NotificationRouting()

    var wirdToOpen: Int64?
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
            NotificationRouting.shared.wirdToOpen = wirdID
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
        return true
    }
}
