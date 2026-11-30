import Foundation
import UserNotifications

/// What the reminder really is right now (shown in Settings, so the user can trust it).
nonisolated enum ReminderStatus: Equatable, Sendable {
    case off
    case scheduled(hour: Int, minute: Int)
    case notAllowed   // enabled by the user, but iOS notifications are not allowed for the app
}

/// The parts of UNUserNotificationCenter the reminder uses (replaced by a fake in unit tests).
protocol NotificationCenterClient {
    func authorizationStatus() async -> UNAuthorizationStatus
    func requestAuthorization() async -> Bool
    func add(_ request: UNNotificationRequest) async throws
    func removePendingRequests(withIdentifiers identifiers: [String])
    func pendingRequest(withIdentifier identifier: String) async -> UNNotificationRequest?
}

struct LiveNotificationCenter: NotificationCenterClient {
    func authorizationStatus() async -> UNAuthorizationStatus {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    func add(_ request: UNNotificationRequest) async throws {
        try await UNUserNotificationCenter.current().add(request)
    }

    func removePendingRequests(withIdentifiers identifiers: [String]) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
    }

    func pendingRequest(withIdentifier identifier: String) async -> UNNotificationRequest? {
        await UNUserNotificationCenter.current().pendingNotificationRequests().first { $0.identifier == identifier }
    }
}

/// The daily reminder (≈ ReminderScheduler + ReminderReceiver + BootReceiver on Android).
///
/// iOS repeats the notification every day by itself, at the exact time, even after a restart or
/// if the app is never opened again. There is nothing to re-arm, unlike AlarmManager on Android.
final class ReminderScheduler {
    static let identifier = "daily-reminder"

    private let center: NotificationCenterClient
    /// The user answered "Allow" to iOS's question while the app was open.
    private var allowedThisSession = false

    init(center: NotificationCenterClient = LiveNotificationCenter()) {
        self.center = center
    }

    #if DEBUG
    /// The last steps taken, shown to UI tests on the reminder screen (debug builds only).
    private(set) var trace: [String] = []
    private func note(_ step: String) { trace = Array((trace + [step]).suffix(12)) }
    #else
    private func note(_ step: String) {}
    #endif

    /// iOS's permission for notifications. After the user tapped "Allow", a reading of "not decided
    /// yet" is out of date (the answer cannot go back to undecided; on the iOS 27 Simulator the
    /// setting was read that way just after "Allow"), so it counts as allowed. A later "denied"
    /// (turned off in the iPhone's Settings) is still reported as it is.
    private func authorization() async -> UNAuthorizationStatus {
        let status = await center.authorizationStatus()
        note("read \(status.rawValue)")
        return status == .notDetermined && allowedThisSession ? .authorized : status
    }

    /// Saves the reminder with iOS. Asks for notification permission the first time it is enabled.
    func apply(enabled: Bool, title: String, body: String, hour: Int, minute: Int) async -> ReminderStatus {
        guard enabled else {
            center.removePendingRequests(withIdentifiers: [Self.identifier])
            return .off
        }
        var status = await authorization()
        var justAllowed = false
        if status == .notDetermined {
            // iOS's own answer to the question counts, not a second reading of the setting right
            // after it (on the iOS 27 Simulator, "Allow" was tapped and the reminder was still
            // reported as not allowed and left unsaved).
            let allowed = await center.requestAuthorization()
            note("asked: \(allowed)")
            if allowed {
                allowedThisSession = true
                justAllowed = true
                status = .authorized
            } else {
                status = await authorization()
            }
        }
        guard Self.isAllowed(status) else {
            center.removePendingRequests(withIdentifiers: [Self.identifier])
            note("apply: not allowed")
            return .notAllowed
        }
        do {
            try await add(Self.request(title: title, body: body, hour: hour, minute: minute), justAllowed: justAllowed)
            note("apply: scheduled")
            return .scheduled(hour: hour, minute: minute)
        } catch {
            note("apply: add failed \(error.localizedDescription)")
            return .notAllowed
        }
    }

    /// Pause between tries when iOS refuses to save just after "Allow" (shorter in unit tests).
    var retryPause: Duration = .milliseconds(400)

    /// Right after the user tapped "Allow", iOS can still refuse to save the reminder for a moment
    /// ("Source is not authorized", seen on the iOS 27 Simulator: the reminder was left unsaved).
    /// Then the save is tried again, for about 3 seconds, before giving up. Any other save is tried once.
    private func add(_ request: UNNotificationRequest, justAllowed: Bool) async throws {
        var failures = 0
        while true {
            do {
                try await center.add(request)
                return
            } catch {
                failures += 1
                note("add failed (\(failures)): \(error.localizedDescription)")
                guard justAllowed, failures < 8 else { throw error }
                try? await Task.sleep(for: retryPause)
            }
        }
    }

    /// At launch: re-saves an enabled reminder so its text follows the current language.
    /// Never asks for permission (that only happens when the user enables the reminder).
    func refresh(enabled: Bool, title: String, body: String, hour: Int, minute: Int) async -> ReminderStatus {
        guard enabled else {
            center.removePendingRequests(withIdentifiers: [Self.identifier])
            return .off
        }
        guard Self.isAllowed(await authorization()) else {
            note("refresh: not allowed")
            return .notAllowed
        }
        try? await center.add(Self.request(title: title, body: body, hour: hour, minute: minute))
        return await status(enabled: true)
    }

    /// The real state, read back from iOS.
    func status(enabled: Bool) async -> ReminderStatus {
        guard enabled else { return .off }
        guard Self.isAllowed(await authorization()) else { return .notAllowed }
        guard let request = await center.pendingRequest(withIdentifier: Self.identifier),
              let trigger = request.trigger as? UNCalendarNotificationTrigger,
              let hour = trigger.dateComponents.hour, let minute = trigger.dateComponents.minute else {
            note("status: no pending reminder")
            return .notAllowed
        }
        return .scheduled(hour: hour, minute: minute)
    }

    static func request(title: String, body: String, hour: Int, minute: Int) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        var time = DateComponents()
        time.hour = hour
        time.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
        // Same identifier every time: a new request replaces the previous one, never duplicates it.
        return UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
    }

    private static func isAllowed(_ status: UNAuthorizationStatus) -> Bool {
        status == .authorized || status == .provisional || status == .ephemeral
    }
}
