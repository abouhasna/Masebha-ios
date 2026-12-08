import XCTest

/// Settings, language switching, themes, fonts, reminder, and the remaining screens.
final class SettingsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testSwitchingLanguageFlipsTheWholeApp() throws {
        let app = launchApp()
        app.openSettings()
        let language = app.element("settings.language")
        app.swipeUpUntil(language)
        language.tap()
        app.text("العربية").tap()
        XCTAssertTrue(app.tabButton("المزيد").waitForExistence(timeout: 5))
        XCTAssertTrue(app.text("الإعدادات").waitForExistence(timeout: 5) || app.text("اللغة").exists)
        app.tab("الأذكار")
        XCTAssertTrue(app.card("Subhan Allah").waitForExistence(timeout: 5))   // the user's texts stay as they are

        relaunch(app)
        XCTAssertTrue(app.tabButton("الأذكار").waitForExistence(timeout: 10))
    }

    /// The owner's case: the app was opened in Arabic (iOS's own bars and lists start right to left),
    /// then switched to English. Every screen is rebuilt left to right, like reopening the app.
    @MainActor
    func testArabicThenEnglishRebuildsTheScreensLeftToRight() throws {
        let app = launchApp(LaunchOptions(language: "ar", systemLanguage: "ar"))
        app.openSettings(moreLabel: "المزيد")
        let language = app.element("settings.language")
        app.swipeUpUntil(language)
        language.tap()
        app.text("English").tap()

        // Rebuilt from the first tab, in English, left to right.
        let azkar = app.tabButton("Azkar")
        XCTAssertTrue(azkar.waitForExistence(timeout: 10))
        let card = app.card("سبحان الله")   // the user's texts stay as they are
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        screenshot(app, "L1-arabic-then-english-list")
        XCTAssertLessThan(azkar.frame.midX, app.tabButton("More").frame.midX, "Tabs are still right to left")
        let menu = card.buttons.matching(identifier: "card.menu").firstMatch
        XCTAssertGreaterThan(menu.frame.midX, card.frame.midX, "The card menu should be on the right in English")

        app.openSettings()
        // The top rows: since iOS 27, rows below the screen exist only once scrolled to.
        XCTAssertTrue(app.element("settings.theme").waitForExistence(timeout: 5))
        assertBackButton(app, onTheLeft: true)
        screenshot(app, "L2-arabic-then-english-settings")
        app.tab("Azkar")
        app.openCard("سبحان الله")
        app.count(3)
        XCTAssertEqual(app.value("counter.current"), "3")
        screenshot(app, "L3-arabic-then-english-counter")
    }

    /// An iPhone in Arabic, and the user picks English on the first launch: iOS opened the app
    /// right to left. Every screen must be left to right, never mirrored (iOS 27 SDK: the back
    /// arrows pointed the wrong way and Settings was drawn as a mirror image).
    @MainActor
    func testArabicIPhoneChoosingEnglishAtFirstLaunch() throws {
        let app = launchApp(LaunchOptions(language: nil, systemLanguage: "ar"))
        XCTAssertTrue(app.element("language.english").waitForExistence(timeout: 10))
        app.element("language.english").tap()
        let azkar = app.tabButton("Azkar")
        XCTAssertTrue(azkar.waitForExistence(timeout: 10))
        XCTAssertLessThan(azkar.frame.midX, app.tabButton("More").frame.midX, "Tabs should be left to right")
        screenshot(app, "L4-arabic-iphone-english-list")
        app.openSettings()
        XCTAssertTrue(app.element("settings.theme").waitForExistence(timeout: 5))
        assertBackButton(app, onTheLeft: true)
        screenshot(app, "L5-arabic-iphone-english-settings")
        app.tab("Azkar")
        app.openCard("Subhan Allah")
        assertBackButton(app, onTheLeft: true)
        screenshot(app, "L6-arabic-iphone-english-counter")
    }

    /// The other way: an iPhone in English, and the user picks Arabic on the first launch.
    @MainActor
    func testEnglishIPhoneChoosingArabicAtFirstLaunch() throws {
        let app = launchApp(LaunchOptions(language: nil, systemLanguage: "en"))
        XCTAssertTrue(app.element("language.arabic").waitForExistence(timeout: 10))
        app.element("language.arabic").tap()
        let azkar = app.tabButton("الأذكار")
        XCTAssertTrue(azkar.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(azkar.frame.midX, app.tabButton("المزيد").frame.midX, "Tabs should be right to left")
        screenshot(app, "L7-english-iphone-arabic-list")
        app.openSettings(moreLabel: "المزيد")
        XCTAssertTrue(app.element("settings.theme").waitForExistence(timeout: 5))
        assertBackButton(app, onTheLeft: false)
        screenshot(app, "L8-english-iphone-arabic-settings")
        app.tab("الأذكار")
        app.openCard("سبحان الله")
        assertBackButton(app, onTheLeft: false)
        screenshot(app, "L9-english-iphone-arabic-counter")
    }

    /// The back button sits on the reading side: left in English, right in Arabic.
    @MainActor
    private func assertBackButton(_ app: XCUIApplication, onTheLeft: Bool, file: StaticString = #filePath,
                                  line: UInt = #line) {
        // Not the counter's own buttons (▶ ☾ − ⋮, ids "counter.…").
        let back = app.navigationBars.buttons.matching(NSPredicate(format: "NOT (identifier BEGINSWITH 'counter.')")).firstMatch
        XCTAssertTrue(back.waitForExistence(timeout: 5), "No back button", file: file, line: line)
        let isLeft = back.frame.midX < app.frame.midX
        XCTAssertEqual(isLeft, onTheLeft, "The back button is on the wrong side", file: file, line: line)
    }

    @MainActor
    func testFreeThemeAndLockedSupporterTheme() throws {
        let app = launchApp()
        app.openSettings()
        app.element("settings.theme").tap()
        XCTAssertTrue(app.element("theme.theme3").waitForExistence(timeout: 5))

        app.element("theme.theme6").tap()   // supporter theme, locked
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        XCTAssertTrue(app.alerts.firstMatch.staticTexts["Supporter theme"].exists)
        app.alerts.firstMatch.buttons["OK"].tap()

        app.element("theme.theme3").tap()   // green, free
        app.tab("Azkar")
        XCTAssertTrue(app.card("Subhan Allah").waitForExistence(timeout: 5))
        app.openCard("Subhan Allah")
        app.count(12)
    }

    @MainActor
    func testLockedFontWithoutSupport() throws {
        let app = launchApp()
        app.openSettings()
        app.element("settings.font").tap()
        app.element("font.cairo").tap()
        XCTAssertTrue(app.alerts.firstMatch.staticTexts["Supporter font"].waitForExistence(timeout: 5))
        app.alerts.firstMatch.buttons["OK"].tap()
        app.element("font.tajawal").tap()   // free
        XCTAssertTrue(app.element("settings.font").waitForExistence(timeout: 5))
        XCTAssertTrue(app.text("Tajawal").exists)
    }

    @MainActor
    func testHijriOffsetChangesTheDate() throws {
        let app = launchApp()
        let date = app.element("list.hijriDate")
        XCTAssertTrue(date.waitForExistence(timeout: 10))
        let before = date.label
        app.openSettings()
        let offset = app.element("settings.hijriOffset")
        app.swipeUpUntil(offset)
        offset.tap()
        app.text("Plus 1 day").tap()
        app.tab("Azkar")
        XCTAssertNotEqual(app.element("list.hijriDate").label, before)
    }

    @MainActor
    func testDailyReminderIsReallyScheduled() throws {
        let app = launchApp()
        app.openSettings()
        app.element("settings.reminder").tap()
        app.setSwitch("reminder.enabled", on: true)
        app.element("reminder.save").tap()
        app.allowSystemAlertIfShown()
        let status = app.element("reminder.status")
        let predicate = NSPredicate(format: "label == %@", "Daily at 08:00")
        expectation(for: predicate, evaluatedWith: status)
        waitForExpectations(timeout: 10)

        app.setSwitch("reminder.enabled", on: false)
        app.element("reminder.save").tap()
        XCTAssertTrue(app.text("Off").waitForExistence(timeout: 5))
    }

    @MainActor
    func testStatisticsTabTotalYearAndResetAll() throws {
        let app = launchApp()
        app.openCard("Subhan Allah")
        app.count(4)
        app.goBack()
        app.openCard("Alhamdulillah")
        app.count(6)
        app.goBack()
        app.tab("Statistics")
        XCTAssertTrue(app.element("stats.total").waitForExistence(timeout: 5))
        XCTAssertEqual(app.value("stats.total"), "10")
        XCTAssertTrue(app.element("stats.days").exists)
        XCTAssertTrue(app.element("stats.weeks").exists)
        XCTAssertEqual(app.value("stats.yearCount"), "10")   // this Hijri year (the default)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "stats-english"
        shot.lifetime = .keepAlways
        add(shot)

        app.buttons["Gregorian"].firstMatch.tap()
        XCTAssertEqual(app.value("stats.yearCount"), "10")   // and this Gregorian year

        app.element("stats.resetAll").tap()
        app.alerts.firstMatch.buttons["Reset"].tap()
        XCTAssertEqual(app.value("stats.total"), "0")
        XCTAssertEqual(app.value("stats.yearCount"), "0")   // today's counts are reset too (Android)
        app.tab("Azkar")
        XCTAssertEqual(app.cardTotal("Alhamdulillah"), "0")
        // The More tab no longer has the total.
        app.tab("More")
        XCTAssertTrue(app.element("more.settings").waitForExistence(timeout: 5))
        XCTAssertFalse(app.element("more.total").exists)
    }

    @MainActor
    func testSavingColorsShowsAConfirmation() throws {
        let app = launchApp(LaunchOptions(language: "ar"))
        app.tab("المزيد")
        app.element("more.settings").tap()
        app.element("settings.colors").tap()
        XCTAssertTrue(app.element("colors.save").waitForExistence(timeout: 5))
        app.element("colors.save").tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        app.alerts.firstMatch.buttons.firstMatch.tap()
    }
}
