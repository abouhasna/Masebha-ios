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
        XCTAssertTrue(app.text("الإعدادات").exists || app.text("اللغة").exists)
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
        XCTAssertTrue(app.element("settings.language").waitForExistence(timeout: 5))
        screenshot(app, "L2-arabic-then-english-settings")
        app.tab("Azkar")
        app.openCard("سبحان الله")
        app.count(3)
        XCTAssertEqual(app.value("counter.current"), "3")
        screenshot(app, "L3-arabic-then-english-counter")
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
    func testMoreTabTotalAndResetAll() throws {
        let app = launchApp()
        app.openCard("Subhan Allah")
        app.count(4)
        app.goBack()
        app.openCard("Alhamdulillah")
        app.count(6)
        app.goBack()
        app.tab("More")
        XCTAssertEqual(app.value("more.total"), "10")
        app.element("more.resetAll").tap()
        app.alerts.firstMatch.buttons["Reset"].tap()
        XCTAssertEqual(app.value("more.total"), "0")
        app.tab("Azkar")
        XCTAssertEqual(app.cardTotal("Alhamdulillah"), "0")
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
