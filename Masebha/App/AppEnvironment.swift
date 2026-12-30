import SwiftUI
import UIKit
import Observation

/// The app's shared services, created once at launch (≈ an Application class on Android).
/// Screens receive it through the SwiftUI environment.
@Observable
final class AppEnvironment {
    let settings: AppSettings
    let entitlements: Entitlements
    let database: AppDatabase
    let store: DhikrStore
    let wirdStore: WirdStore
    let backupStore: BackupStore
    let supportStore: SupportStore
    let sound: SoundPlayer
    let haptics: Haptics
    let reminders: ReminderScheduler
    /// The reminder as iOS really has it (refreshed at launch and after every change).
    var reminderStatus: ReminderStatus = .off
    /// UI tests turn the launch popups and the rating prompt off.
    @ObservationIgnored var launchPopupsEnabled = true
    /// Debug builds only: a sample announcement document instead of the real one (UI tests).
    @ObservationIgnored var announcementOverride: Data?
    @ObservationIgnored private var launchPopupDecided = false
    @ObservationIgnored private var launchCounted = false
    /// True after switching from Arabic to English while the app runs (see `matchUIKitDirection`).
    private(set) var forcesLeftToRight = false

    init(settings: AppSettings, entitlements: Entitlements, database: AppDatabase,
         sound: SoundPlayer = SoundPlayer(), haptics: Haptics = Haptics(),
         reminders: ReminderScheduler = ReminderScheduler()) {
        self.settings = settings
        self.entitlements = entitlements
        self.database = database
        self.store = DhikrStore(database: database)
        self.wirdStore = WirdStore(database: database)
        self.backupStore = BackupStore(database: database)
        self.supportStore = SupportStore(entitlements: entitlements)
        self.sound = sound
        self.haptics = haptics
        self.reminders = reminders
    }

    // MARK: Appearance currently in effect

    var palette: ThemePalette { settings.effectivePalette(isSupporter: entitlements.isSupporter) }
    var showsPattern: Bool { settings.showsPattern(isSupporter: entitlements.isSupporter) }
    var fontFamily: FontFamily { settings.effectiveFont(isSupporter: entitlements.isSupporter) }

    // MARK: Language

    /// First launch: the user picked a language. Creates the starter adhkar in that language.
    func completeOnboarding(with language: AppLanguage) throws {
        applyLanguage(language)
        try seedIfNeeded()
        settings.languageChosen = true
    }

    /// Switches the app language instantly (Settings → Language).
    func changeLanguage(to language: AppLanguage) {
        guard language != settings.language else { return }
        applyLanguage(language)
        Task {   // the reminders' text follows the language
            await refreshReminder()
            await refreshWirdReminders()
        }
    }

    private func applyLanguage(_ language: AppLanguage) {
        settings.language = language
        Localizer.shared.setLanguage(language)
        // System screens (share sheet, file picker…) follow this from the next launch.
        UserDefaults.standard.set([language.rawValue], forKey: "AppleLanguages")
        matchUIKitDirection(to: language)
    }

    /// iOS's own parts of the screens (bars, lists, text boxes) take their direction once, when the
    /// app opens. Opened in Arabic and then switched to English, they stayed right to left and the
    /// English came out mirrored (owner's test on an iPhone). In that case they are now forced left
    /// to right and RootView rebuilds every screen, like reopening the app. (Opened in English and
    /// then switched to Arabic already worked: SwiftUI turns its screens right to left by itself.)
    private func matchUIKitDirection(to language: AppLanguage) {
        applyLayoutDirection()
        let force = UIApplication.shared.userInterfaceLayoutDirection == .rightToLeft && !language.isRightToLeft
        guard force != forcesLeftToRight else { return }
        UIView.appearance().semanticContentAttribute = force ? .forceLeftToRight : .unspecified
        forcesLeftToRight = force
    }

    /// Gives iOS's own parts of the screens the app language's direction, for the whole window.
    /// Needed since the iOS 27 SDK: when iOS opened the app in Arabic and the app is in English
    /// (an Arabic iPhone choosing English, or a switch to English while the app runs), the back
    /// arrows pointed the wrong way and some lists were drawn as a mirror image. When the two
    /// languages agree this changes nothing. Called on every language change (the first choice
    /// included) and when the root screen appears after a launch (before that there is no window).
    /// Never on iOS 17: there it turns the lists and menus a second time, and Arabic came out as a
    /// mirror image (seen on iOS 17.5; iOS 18 and later are right).
    func applyLayoutDirection() {
        guard #available(iOS 18.0, *) else { return }
        let direction: UITraitEnvironmentLayoutDirection = settings.language.isRightToLeft ? .rightToLeft : .leftToRight
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes {
            scene.traitOverrides.layoutDirection = direction
        }
    }

    /// Creates the 7 starter adhkar once. Safe to call again: it never duplicates them and never
    /// re-creates them after the user deleted them.
    func seedIfNeeded() throws {
        guard !settings.didSeed else { return }
        try store.seedIfEmpty(SeedData.items())
        settings.didSeed = true
    }

    // MARK: Wird

    /// Adds the default wirds the first time a supporter opens the Wird tab (all or nothing).
    /// If it fails, the flag stays off and it is tried again next time.
    func addDefaultWirdsIfNeeded(now: Date = Date()) throws {
        guard !settings.wirdDefaultsAdded else { return }
        var wirds: [NewWird] = []
        if let myAzkar = WirdDefaults.myAzkar(named: tr("wird.default_azkar_name"), from: try store.allDhikr()) {
            wirds.append(myAzkar)
        }
        wirds += try WirdDefaults.builtIn()
        try wirdStore.addAll(wirds, now: now)
        settings.wirdDefaultsAdded = true
    }

    // MARK: Backup

    /// Writes a backup file into a temporary folder (older ones are removed) and returns it.
    func exportBackup(now: Date = Date()) throws -> URL {
        let data = try backupStore.read()
        let file = BackupFile(dhikr: data.dhikr, daily: data.daily, colors: settings.backupColors(),
                              settings: settings.backupSettings(), wird: data.wird)
        let json = try BackupCodec.encode(file, exportedAt: now, versionCode: Int(AppInfo.build) ?? 0)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("backups", isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appendingPathComponent(BackupCodec.fileName(for: now))
        try json.write(to: url, options: .atomic)
        return url
    }

    /// Reads and fully checks a backup file. Nothing is changed yet.
    func readBackup(at url: URL) throws -> BackupFile {
        let accessing = url.startAccessingSecurityScopedResource()
        defer { if accessing { url.stopAccessingSecurityScopedResource() } }
        if let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, size > BackupCodec.maximumBytes {
            throw BackupError.tooLarge
        }
        return try BackupCodec.decode(Data(contentsOf: url))
    }

    /// Replaces the user's data with a checked backup (a full replace, like Android).
    /// The database part is one transaction: if it fails, nothing changes at all.
    /// Wird data is always restored (it stays locked until the user is a supporter).
    func importBackup(_ file: BackupFile) throws {
        try backupStore.replace(dhikr: file.dhikr, daily: file.daily, wird: file.wird)
        settings.applyBackup(settings: file.settings, colors: file.colors)
        settings.didSeed = true
        settings.languageChosen = true
        if file.wird != nil {
            settings.wirdDefaultsAdded = true   // the backup holds the user's own wird list
        }
        if let code = file.settings[AppSettings.Keys.language]?.string, let language = AppLanguage(rawValue: code),
           language != settings.language {
            applyLanguage(language)
        }
        Task {
            await refreshReminder()
            await refreshWirdReminders()
        }
    }

    // MARK: Launch popups, promos and rating

    /// Counts this launch once (Android launch_count), when the screens first show. Not at startup:
    /// iOS may start the app in the background, and that is not a launch.
    func countLaunchOnce() {
        guard !launchCounted else { return }
        launchCounted = true
        settings.launchCount += 1
    }

    /// The one popup of this launch (at most), already marked as shown. Call it once per launch.
    func nextLaunchPopup() async -> LaunchPopup? {
        countLaunchOnce()
        guard launchPopupsEnabled, !launchPopupDecided else { return nil }
        launchPopupDecided = true
        let state = LaunchState(launchCount: settings.launchCount, welcomeShown: settings.welcomeShown,
                                announcementVersionShown: settings.announcementVersionShown,
                                telegramPromoShown: settings.telegramPromoShown)
        var announcement: Announcement?
        if LaunchPopups.needsAnnouncement(state) {
            let english = settings.language == .english
            if let announcementOverride {
                announcement = Announcement.parse(announcementOverride, english: english)
            } else {
                announcement = await RemoteContent.fetchAnnouncement(english: english)
            }
        }
        guard let popup = LaunchPopups.choose(state, announcement: announcement) else { return nil }
        switch popup {   // shown once, whatever the user answers (Android)
        case .welcome: settings.welcomeShown = true
        case .announcement(let item): settings.announcementVersionShown = item.version
        case .telegram: settings.telegramPromoShown = true
        }
        return popup
    }

    /// True once, from the 7th launch: time to show Apple's rating prompt (after counting).
    func takeReviewTurn() -> Bool {
        countLaunchOnce()
        guard launchPopupsEnabled,
              LaunchPopups.shouldAskForReview(launchCount: settings.launchCount, alreadyAsked: settings.reviewRequested) else {
            return false
        }
        settings.reviewRequested = true
        return true
    }

    // MARK: Reminder

    /// Saves waiting for their answer (one may be showing iOS's notification question).
    ///
    /// Answering that question brings the app back to the foreground, which refreshes the reminder.
    /// That refresh could read the permission a moment before iOS stored the answer and write "not
    /// allowed" over the save's "scheduled" (seen in CI after tapping Allow). While a save runs, its
    /// own answer is the one shown: a refresh then changes nothing.
    @ObservationIgnored private var remindersBeingSaved = 0
    /// Saves started so far: a refresh that overlapped any of them keeps its result to itself.
    @ObservationIgnored private var reminderSavesStarted = 0

    func refreshReminder() async {
        guard remindersBeingSaved == 0 else { return }
        let savesBefore = reminderSavesStarted
        let status = await reminders.refresh(
            enabled: settings.reminderEnabled, title: reminderTitle, body: tr("reminder.body"),
            hour: settings.reminderHour, minute: settings.reminderMinute)
        guard reminderSavesStarted == savesBefore else { return }   // a save started meanwhile: its answer wins
        reminderStatus = status
    }

    func saveReminder(enabled: Bool, title: String, hour: Int, minute: Int) async {
        reminderSavesStarted += 1
        remindersBeingSaved += 1
        defer { remindersBeingSaved -= 1 }
        settings.reminderEnabled = enabled
        settings.reminderTitle = title
        settings.reminderHour = hour
        settings.reminderMinute = minute
        reminderStatus = await reminders.apply(
            enabled: enabled, title: reminderTitle, body: tr("reminder.body"), hour: hour, minute: minute)
    }

    /// A blank title falls back to the app name, like Android.
    private var reminderTitle: String {
        let title = settings.reminderTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? tr("app.name") : title
    }

    // MARK: Wird reminders

    /// Saves a wird's daily reminder (minutes after midnight; nil turns it off), then asks iOS to
    /// show it. The time is saved first, so it is kept even if notifications are not allowed yet.
    /// Returns what iOS has: `.notAllowed` when notifications are off for the app.
    func saveWirdReminder(_ minute: Int?, for wirdID: Int64) async throws -> ReminderStatus {
        remindersBeingSaved += 1
        defer { remindersBeingSaved -= 1 }
        try wirdStore.setReminder(minute, for: wirdID)
        guard let name = try wirdStore.name(of: wirdID) else { throw WirdError.notFound }
        let reminder = minute.map { WirdReminder(wirdID: wirdID, name: name, minute: $0) }
        return await reminders.applyWird(reminder, wirdID: wirdID, body: tr("reminder.body"))
    }

    /// iOS holds exactly the saved wird reminders, for supporters (≈ Android's rescheduleAll).
    /// When support ends they are removed from iOS but stay saved, and come back with support.
    /// Called at launch, on return to the app, and after wird changes, an import or a support change.
    func refreshWirdReminders() async {
        guard remindersBeingSaved == 0, let saved = try? wirdStore.reminders() else { return }
        await reminders.refreshWirds(entitlements.isSupporter ? saved : [], body: tr("reminder.body"))
    }
}

/// The 7 adhkar created on first launch, in the chosen language (same list as Android).
enum SeedData {
    static func items() -> [(name: String, loopSize: Int)] {
        [
            (tr("seed.subhan_allah"), 33),
            (tr("seed.alhamdulillah"), 33),
            (tr("seed.allahu_akbar"), 33),
            (tr("seed.salah_muhammad"), 33),
            (tr("seed.istighfar"), 100),
            (tr("seed.la_ilaha_illallah"), 33),
            (tr("seed.subhan_allah_wabihamdih"), 33),
        ]
    }
}
