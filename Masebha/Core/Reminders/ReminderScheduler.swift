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
    func pendingIdentifiers() async -> [String]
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

    func pendingIdentifiers() async -> [String] {
        await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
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

    /// Notification permission, asked the first time. `justAllowed`: the user tapped "Allow" now.
    private func permission() async -> (allowed: Bool, justAllowed: Bool) {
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
        return (Self.isAllowed(status), justAllowed)
    }

    /// Saves the reminder with iOS. Asks for notification permission the first time it is enabled.
    func apply(enabled: Bool, title: String, body: String, hour: Int, minute: Int) async -> ReminderStatus {
        guard enabled else {
            center.removePendingRequests(withIdentifiers: [Self.identifier])
            return .off
        }
        let access = await permission()
        guard access.allowed else {
            center.removePendingRequests(withIdentifiers: [Self.identifier])
            note("apply: not allowed")
            return .notAllowed
        }
        do {
            try await add(Self.request(title: title, body: body, hour: hour, minute: minute),
                          justAllowed: access.justAllowed)
            note("apply: scheduled")
            return .scheduled(hour: hour, minute: minute)
        } catch {
            note("apply: add failed \(error.localizedDescription)")
            return .notAllowed
        }
    }

    // MARK: Wird reminders

    /// Wird reminders are named "wird-reminder-<wird id>"; the notification carries the id, so a tap
    /// opens that wird (NotificationHandler).
    nonisolated static let wirdPrefix = "wird-reminder-"
    nonisolated static let wirdKey = "wirdID"

    nonisolated static func wirdIdentifier(_ wirdID: Int64) -> String { wirdPrefix + String(wirdID) }

    /// Saves one wird's daily reminder with iOS (nil removes it). Asks for permission the first
    /// time. When notifications are not allowed nothing is added; the time stays saved and the
    /// reminder is added at a later refresh, once they are.
    func applyWird(_ reminder: WirdReminder?, wirdID: Int64, body: String) async -> ReminderStatus {
        guard let reminder else {
            center.removePendingRequests(withIdentifiers: [Self.wirdIdentifier(wirdID)])
            return .off
        }
        let access = await permission()
        guard access.allowed else {
            note("wird: not allowed")
            return .notAllowed
        }
        do {
            try await add(Self.wirdRequest(reminder, body: body), justAllowed: access.justAllowed)
            note("wird: scheduled")
            return .scheduled(hour: reminder.minute / 60, minute: reminder.minute % 60)
        } catch {
            note("wird: add failed \(error.localizedDescription)")
            return .notAllowed
        }
    }

    /// At launch and after changes: iOS holds exactly these wird reminders (their text follows the
    /// language and the wird's name). Reminders of other wirds (deleted, turned off, or all of them
    /// when support has ended) are removed. Never asks for permission: while notifications are not
    /// allowed, nothing is added and nothing wanted is removed.
    func refreshWirds(_ reminders: [WirdReminder], body: String) async {
        let wanted = Set(reminders.map { Self.wirdIdentifier($0.wirdID) })
        let stale = await center.pendingIdentifiers().filter { $0.hasPrefix(Self.wirdPrefix) && !wanted.contains($0) }
        if !stale.isEmpty {
            center.removePendingRequests(withIdentifiers: stale)
        }
        guard !reminders.isEmpty, Self.isAllowed(await authorization()) else { return }
        for reminder in reminders {
            try? await center.add(Self.wirdRequest(reminder, body: body))
        }
    }

    /// Every day at the wird's time: its name as the title.
    static func wirdRequest(_ reminder: WirdReminder, body: String) -> UNNotificationRequest {
        let content = UNMutableNotificationContent()
        content.title = reminder.name
        content.body = body
        content.sound = .default
        content.userInfo = [wirdKey: reminder.wirdID]
        var time = DateComponents()
        time.hour = reminder.minute / 60
        time.minute = reminder.minute % 60
        let trigger = UNCalendarNotificationTrigger(dateMatching: time, repeats: true)
        return UNNotificationRequest(identifier: wirdIdentifier(reminder.wirdID), content: content, trigger: trigger)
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
