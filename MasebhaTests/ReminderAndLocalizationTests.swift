import Foundation
import Testing
import UserNotifications
@testable import Masebha

/// Fake notification center: records what the reminder asks iOS to do.
@MainActor
final class FakeNotificationCenter: NotificationCenterClient {
    var status: UNAuthorizationStatus
    var grantOnRequest: Bool
    var requests: [String: UNNotificationRequest] = [:]
    var permissionRequests = 0
    /// iOS still reports the old status for a moment after the user answers.
    var statusUpdatesLate = false
    /// iOS's question stays on screen until the test calls `answer()`.
    var holdsAnswer = false
    private var waitingForAnswer: CheckedContinuation<Void, Never>?
    var isAsking: Bool { waitingForAnswer != nil }

    init(status: UNAuthorizationStatus, grantOnRequest: Bool = true) {
        self.status = status
        self.grantOnRequest = grantOnRequest
    }

    func answer() {
        waitingForAnswer?.resume()
        waitingForAnswer = nil
    }

    func authorizationStatus() async -> UNAuthorizationStatus { status }

    func requestAuthorization() async -> Bool {
        permissionRequests += 1
        if holdsAnswer {
            await withCheckedContinuation { waitingForAnswer = $0 }
        }
        if !statusUpdatesLate {
            status = grantOnRequest ? .authorized : .denied
        }
        return grantOnRequest
    }

    /// iOS refuses this many saves first ("Source is not authorized", just after Allow).
    var refusedSaves = 0
    var saveAttempts = 0

    func add(_ request: UNNotificationRequest) async throws {
        saveAttempts += 1
        if refusedSaves > 0 {
            refusedSaves -= 1
            throw NSError(domain: "UNErrorDomain", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "Source is not authorized"])
        }
        requests[request.identifier] = request
    }

    func removePendingRequests(withIdentifiers identifiers: [String]) {
        for id in identifiers { requests[id] = nil }
    }

    func pendingRequest(withIdentifier identifier: String) async -> UNNotificationRequest? { requests[identifier] }
}

@MainActor
struct ReminderSchedulerTests {
    @Test func enablingSchedulesOneRepeatingDailyNotification() async throws {
        let center = FakeNotificationCenter(status: .authorized)
        let scheduler = ReminderScheduler(center: center)
        let status = await scheduler.apply(enabled: true, title: "مسبحة", body: "حان وقت الذكر", hour: 21, minute: 5)
        #expect(status == .scheduled(hour: 21, minute: 5))
        #expect(center.requests.count == 1)
        let request = try #require(center.requests[ReminderScheduler.identifier])
        let trigger = try #require(request.trigger as? UNCalendarNotificationTrigger)
        #expect(trigger.repeats)
        #expect(trigger.dateComponents.hour == 21 && trigger.dateComponents.minute == 5)
        #expect(trigger.dateComponents.day == nil)   // every day
        #expect(request.content.title == "مسبحة")
        #expect(request.content.body == "حان وقت الذكر")
    }

    @Test func savingAgainReplacesInsteadOfDuplicating() async {
        let center = FakeNotificationCenter(status: .authorized)
        let scheduler = ReminderScheduler(center: center)
        _ = await scheduler.apply(enabled: true, title: "T", body: "B", hour: 8, minute: 0)
        _ = await scheduler.apply(enabled: true, title: "T", body: "B", hour: 9, minute: 30)
        #expect(center.requests.count == 1)
        #expect(await scheduler.status(enabled: true) == .scheduled(hour: 9, minute: 30))
    }

    @Test func disablingRemovesTheNotification() async {
        let center = FakeNotificationCenter(status: .authorized)
        let scheduler = ReminderScheduler(center: center)
        _ = await scheduler.apply(enabled: true, title: "T", body: "B", hour: 8, minute: 0)
        #expect(await scheduler.apply(enabled: false, title: "T", body: "B", hour: 8, minute: 0) == .off)
        #expect(center.requests.isEmpty)
    }

    @Test func asksPermissionOnlyWhenEnablingTheFirstTime() async {
        let center = FakeNotificationCenter(status: .notDetermined)
        let scheduler = ReminderScheduler(center: center)
        #expect(await scheduler.apply(enabled: true, title: "T", body: "B", hour: 8, minute: 0) == .scheduled(hour: 8, minute: 0))
        #expect(center.permissionRequests == 1)
    }

    @Test func refusedPermissionIsReportedAndNothingIsScheduled() async {
        let center = FakeNotificationCenter(status: .notDetermined, grantOnRequest: false)
        let scheduler = ReminderScheduler(center: center)
        #expect(await scheduler.apply(enabled: true, title: "T", body: "B", hour: 8, minute: 0) == .notAllowed)
        #expect(center.requests.isEmpty)
    }

    @Test func allowingSchedulesEvenWhileIOSStillReportsTheOldStatus() async {
        let center = FakeNotificationCenter(status: .notDetermined)
        center.statusUpdatesLate = true
        let scheduler = ReminderScheduler(center: center)
        #expect(await scheduler.apply(enabled: true, title: "T", body: "B", hour: 8, minute: 0) == .scheduled(hour: 8, minute: 0))
        #expect(center.requests.count == 1)
    }

    @Test func refusingWhileIOSStillReportsTheOldStatusSchedulesNothing() async {
        let center = FakeNotificationCenter(status: .notDetermined, grantOnRequest: false)
        center.statusUpdatesLate = true
        let scheduler = ReminderScheduler(center: center)
        #expect(await scheduler.apply(enabled: true, title: "T", body: "B", hour: 8, minute: 0) == .notAllowed)
        #expect(center.requests.isEmpty)
    }

    /// Seen on the iOS 27 Simulator: "Allow" tapped, then iOS refused the save for a moment.
    @Test func justAfterAllowARefusedSaveIsTriedAgain() async {
        let center = FakeNotificationCenter(status: .notDetermined)
        center.refusedSaves = 2
        let scheduler = ReminderScheduler(center: center)
        scheduler.retryPause = .zero
        #expect(await scheduler.apply(enabled: true, title: "T", body: "B", hour: 8, minute: 0) == .scheduled(hour: 8, minute: 0))
        #expect(center.saveAttempts == 3)
        #expect(center.requests.count == 1)
    }

    @Test func aSaveThatIOSKeepsRefusingIsReportedAfterAFewTries() async {
        let center = FakeNotificationCenter(status: .notDetermined)
        center.refusedSaves = 100
        let scheduler = ReminderScheduler(center: center)
        scheduler.retryPause = .zero
        #expect(await scheduler.apply(enabled: true, title: "T", body: "B", hour: 8, minute: 0) == .notAllowed)
        #expect(center.saveAttempts == 8)
        #expect(center.requests.isEmpty)
    }

    @Test func aRefusedSaveIsNotRetriedWhenPermissionWasGivenEarlier() async {
        let center = FakeNotificationCenter(status: .authorized)
        center.refusedSaves = 1
        let scheduler = ReminderScheduler(center: center)
        scheduler.retryPause = .zero
        #expect(await scheduler.apply(enabled: true, title: "T", body: "B", hour: 8, minute: 0) == .notAllowed)
        #expect(center.saveAttempts == 1)
    }

    @Test func afterAllowAnOutOfDateNotDecidedReadingStillCountsAsAllowed() async {
        let center = FakeNotificationCenter(status: .notDetermined)
        center.statusUpdatesLate = true   // iOS keeps reporting "not determined" after Allow
        let scheduler = ReminderScheduler(center: center)
        #expect(await scheduler.apply(enabled: true, title: "T", body: "B", hour: 8, minute: 0) == .scheduled(hour: 8, minute: 0))
        #expect(await scheduler.refresh(enabled: true, title: "T", body: "B", hour: 8, minute: 0) == .scheduled(hour: 8, minute: 0))
        #expect(await scheduler.status(enabled: true) == .scheduled(hour: 8, minute: 0))
        // Turned off later in the iPhone's Settings: reported as it is.
        center.status = .denied
        #expect(await scheduler.status(enabled: true) == .notAllowed)
        #expect(center.permissionRequests == 1)
    }

    @Test func launchRefreshNeverAsksForPermission() async {
        let center = FakeNotificationCenter(status: .notDetermined)
        let scheduler = ReminderScheduler(center: center)
        #expect(await scheduler.refresh(enabled: true, title: "T", body: "B", hour: 8, minute: 0) == .notAllowed)
        #expect(center.permissionRequests == 0)
    }

    @Test func launchRefreshUpdatesTheText() async {
        let center = FakeNotificationCenter(status: .authorized)
        let scheduler = ReminderScheduler(center: center)
        _ = await scheduler.apply(enabled: true, title: "T", body: "حان وقت الذكر", hour: 8, minute: 0)
        _ = await scheduler.refresh(enabled: true, title: "T", body: "Time to remember Allah", hour: 8, minute: 0)
        #expect(center.requests[ReminderScheduler.identifier]?.content.body == "Time to remember Allah")
    }
}

/// The reminder status the app shows (Settings and the reminder screen).
@MainActor
struct ReminderStatusTests {
    private func environment(_ center: FakeNotificationCenter) throws -> AppEnvironment {
        let name = "reminder-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: name))
        defaults.removePersistentDomain(forName: name)
        return AppEnvironment(settings: AppSettings(defaults: defaults), entitlements: Entitlements(defaults: defaults),
                              database: try AppDatabase.inMemory(), reminders: ReminderScheduler(center: center))
    }

    /// Tapping Allow brings the app back to the foreground, which refreshes the reminder while iOS
    /// still reports the old permission. That refresh must not write "not allowed" over the save.
    @Test func comingBackFromThePermissionQuestionKeepsTheSavedReminder() async throws {
        let center = FakeNotificationCenter(status: .notDetermined)
        center.statusUpdatesLate = true
        center.holdsAnswer = true
        let environment = try environment(center)

        let save = Task { await environment.saveReminder(enabled: true, title: "", hour: 8, minute: 0) }
        for _ in 0..<1000 where !center.isAsking { await Task.yield() }
        try #require(center.isAsking)

        await environment.refreshReminder()   // the app is active again; iOS still says "not determined"
        #expect(environment.reminderStatus == .off)   // unchanged: the save's answer is still coming

        center.answer()   // Allow
        await save.value
        #expect(environment.reminderStatus == .scheduled(hour: 8, minute: 0))
        #expect(center.requests.count == 1)

        // Later refreshes work as before.
        center.status = .authorized
        await environment.refreshReminder()
        #expect(environment.reminderStatus == .scheduled(hour: 8, minute: 0))
    }
}

@MainActor
struct LocalizationTests {
    private func strings(_ language: String) throws -> [String: String] {
        let url = try #require(Bundle.main.url(forResource: "Localizable", withExtension: "strings",
                                               subdirectory: nil, localization: language))
        let dictionary = try #require(NSDictionary(contentsOf: url) as? [String: String])
        return dictionary
    }

    @Test func arabicAndEnglishHaveTheSameKeys() throws {
        let arabic = try strings("ar")
        let english = try strings("en")
        #expect(arabic.count > 150)
        #expect(Set(arabic.keys) == Set(english.keys))
        #expect(arabic.values.allSatisfy { !$0.isEmpty })
        #expect(english.values.allSatisfy { !$0.isEmpty })
    }

    @Test func switchingLanguageChangesTheText() {
        let localizer = Localizer.shared
        let original = localizer.language
        defer { localizer.setLanguage(original) }

        localizer.setLanguage(.english)
        #expect(tr("tab.azkar") == "Azkar")
        #expect(tr("card.opened.today", "09:42") == "Today 09:42")
        localizer.setLanguage(.arabic)
        #expect(tr("tab.azkar") == "الأذكار")
        #expect(tr("timer.set_format", 1.5) == "تم ضبط المؤقت على 1.5 ثانية")
    }

    @Test func seedsFollowTheChosenLanguage() {
        let localizer = Localizer.shared
        let original = localizer.language
        defer { localizer.setLanguage(original) }

        localizer.setLanguage(.arabic)
        let arabic = SeedData.items()
        localizer.setLanguage(.english)
        let english = SeedData.items()
        #expect(arabic.count == 7 && english.count == 7)
        #expect(arabic.first?.name == "سبحان الله")
        #expect(english.first?.name == "Subhan Allah")
        #expect(arabic.map(\.loopSize) == [33, 33, 33, 33, 100, 33, 33])
    }
}
