import XCTest

/// The App Store screenshots, in Arabic and English, as a supporter with sample data.
/// Runs only in CI's on-demand "App Store screenshots" run (scripts/ci/store-screenshots.sh, on the
/// 6.9-inch iPhone that App Store Connect asks for); skipped everywhere else.
/// Named "<language>-<order>-<screen>", in the order they go on the App Store page.
final class StoreScreenshotsTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(ProcessInfo.processInfo.environment["STORE_SCREENSHOTS"] == nil,
                      "Only in the App Store screenshots run")
    }

    @MainActor
    func testArabic() throws {
        takeScreenshots(Texts(language: "ar", dhikr: "سبحان الله", azkarTab: "الأذكار", wirdTab: "الأوراد",
                              moreTab: "المزيد", todayCount: "عدد اليوم", editTimer: "تعديل المؤقت",
                              auto: "تلقائي", theme: "theme8", font: "reemkufi"))
    }

    @MainActor
    func testEnglish() throws {
        takeScreenshots(Texts(language: "en", dhikr: "Subhan Allah", azkarTab: "Azkar", wirdTab: "Wird",
                              moreTab: "More", todayCount: "Today count", editTimer: "Edit timer",
                              auto: "Auto", theme: "theme9", font: "cairo"))
    }

    private struct Texts {
        let language: String
        let dhikr: String
        let azkarTab: String
        let wirdTab: String
        let moreTab: String
        let todayCount: String
        let editTimer: String
        let auto: String
        /// The supporter theme and font of the last counter screenshot.
        let theme: String
        let font: String
    }

    @MainActor
    private func takeScreenshots(_ t: Texts) {
        let app = launchApp(LaunchOptions(language: t.language, supporter: true, demoData: true))
        XCTAssertTrue(app.card(t.dhikr).waitForExistence(timeout: 10))
        screenshot(app, "\(t.language)-1-list")

        // The counter, with today's count and this session's.
        app.openCard(t.dhikr)
        app.count(21)
        app.buttons["counter.more"].tap()
        app.tapItem(t.todayCount)
        XCTAssertTrue(app.element("counter.today").waitForExistence(timeout: 5))
        screenshot(app, "\(t.language)-2-counter")

        // Power saving: the black screen (also hides what you are doing from others).
        app.buttons["counter.power"].tap()
        XCTAssertTrue(app.element("counter.powerClose").waitForExistence(timeout: 5))
        sleep(1)
        screenshot(app, "\(t.language)-8-dark-screen")
        app.element("counter.powerClose").tap()

        // Auto-Count: the "tap 4 times at your pace" screen.
        app.buttons["counter.more"].tap()
        app.tapItem(t.editTimer)
        XCTAssertTrue(app.element("timer.value").waitForExistence(timeout: 5))
        app.buttons[t.auto].firstMatch.tap()
        XCTAssertTrue(app.element("timer.tapHere").waitForExistence(timeout: 5))
        screenshot(app, "\(t.language)-3-auto-count")
        for _ in 0..<4 { app.element("timer.tapHere").tap() }
        XCTAssertTrue(app.element("timer.autoResult").waitForExistence(timeout: 5))
        app.buttons["timer.start"].tap()
        app.buttons["counter.timer"].tap()   // stops it again
        app.goBack()

        // A wird in progress (the morning azkar; its name is Arabic in both languages).
        app.tab(t.wirdTab)
        XCTAssertTrue(app.wirdCard("أذكار الصباح").waitForExistence(timeout: 10))
        app.openWird("أذكار الصباح")
        app.element("counter.current").tap()   // the first zikr's target is 1: moves on to the next
        app.count(2)
        screenshot(app, "\(t.language)-4-wird")
        app.goBack()

        // Settings, then the themes.
        app.openSettings(moreLabel: t.moreTab)
        XCTAssertTrue(app.element("settings.theme").waitForExistence(timeout: 5))
        screenshot(app, "\(t.language)-7-settings")
        app.element("settings.theme").tap()
        XCTAssertTrue(app.element("theme.\(t.theme)").waitForExistence(timeout: 5))
        screenshot(app, "\(t.language)-5-themes")

        // The counter in a supporter theme and font.
        app.element("theme.\(t.theme)").tap()
        app.element("settings.font").tap()
        app.element("font.\(t.font)").tap()
        app.tab(t.azkarTab)
        XCTAssertTrue(app.card(t.dhikr).waitForExistence(timeout: 5))
        app.openCard(t.dhikr)
        app.count(9)
        screenshot(app, "\(t.language)-6-theme-counter")
    }
}
