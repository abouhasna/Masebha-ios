import XCTest

/// Goal mode, "Counted outside the app today?", the top bar's Support button, and the statistics.
final class GoalAndStatsTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func goalStatus(_ app: XCUIApplication, _ name: String) -> String {
        app.scrollToCard(name).descendants(matching: .any).matching(identifier: "card.goalStatus").firstMatch.label
    }

    @MainActor
    private func openStatistics(_ app: XCUIApplication, tab: String = "Statistics") {
        app.tab(tab)
        XCTAssertTrue(app.element("stats.streak").waitForExistence(timeout: 5))
    }

    // MARK: Goal mode

    /// One loop today completes a dhikr, and the counter continues today's loop.
    @MainActor
    func testGoalModeFollowsTodaysLoop() throws {
        let app = launchApp()
        XCTAssertTrue(app.card("Subhan Allah").waitForExistence(timeout: 10))
        XCTAssertFalse(app.element("card.goalStatus").exists)   // off by default: the date is shown
        app.openSettings()
        app.setSwitch("settings.goalMode", on: true)
        app.tab("Azkar")
        XCTAssertEqual(goalStatus(app, "Subhan Allah"), "Not started")
        XCTAssertFalse(app.element("card.lastOpened").exists)

        app.openCard("Subhan Allah")
        app.count(3)
        app.goBack()
        XCTAssertEqual(goalStatus(app, "Subhan Allah"), "In progress")
        XCTAssertEqual(goalStatus(app, "Alhamdulillah"), "Not started")

        // Opened again: today's loop goes on from 3.
        app.openCard("Subhan Allah")
        XCTAssertEqual(app.value("counter.current"), "3")
        app.count(1)
        XCTAssertEqual(app.value("counter.current"), "4")
        app.goBack()

        // 29 counted outside: 33 today, the loop is complete.
        app.cardMenu("Subhan Allah", choose: "Counted outside the app today?")
        app.textFields["outside.count"].tap()
        app.textFields["outside.count"].typeText("29")
        app.element("outside.add").tap()
        XCTAssertTrue(app.element("outside.add").waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.cardTotal("Subhan Allah"), "33")
        XCTAssertEqual(goalStatus(app, "Subhan Allah"), "Done")
        screenshot(app, "goal-mode-list")
        app.openCard("Subhan Allah")
        XCTAssertEqual(app.value("counter.current"), "0")   // the next loop
        app.count(2)
        app.goBack()
        XCTAssertEqual(goalStatus(app, "Subhan Allah"), "Done")

        // Kept after a relaunch, and the date is back when it is turned off.
        relaunch(app)
        XCTAssertTrue(app.card("Subhan Allah").waitForExistence(timeout: 10))
        XCTAssertEqual(goalStatus(app, "Subhan Allah"), "Done")
        app.openSettings()
        app.setSwitch("settings.goalMode", on: false)
        app.tab("Azkar")
        XCTAssertTrue(app.element("card.lastOpened").waitForExistence(timeout: 5))
        app.openCard("Subhan Allah")
        XCTAssertEqual(app.value("counter.current"), "0")   // as before goal mode: a visit starts at 0
        XCTAssertEqual(app.value("counter.total"), "35")
    }

    @MainActor
    func testTheGoalTipOpensSettingsAndCloses() throws {
        let app = launchApp(LaunchOptions(goalTip: true))
        XCTAssertTrue(app.element("goal.tip").waitForExistence(timeout: 10))
        screenshot(app, "goal-tip")
        app.element("goal.tip").tap()
        XCTAssertTrue(app.element("settings.goalMode").waitForExistence(timeout: 5))
        app.goBack()
        XCTAssertTrue(app.element("goal.tip").waitForExistence(timeout: 5))
        app.element("goal.tip.close").tap()
        XCTAssertTrue(app.element("goal.tip").waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.card("Subhan Allah").exists)

        app.terminate()
        let again = launchApp(LaunchOptions(reset: false, language: nil, goalTip: true))
        XCTAssertTrue(again.card("Subhan Allah").waitForExistence(timeout: 10))
        XCTAssertFalse(again.element("goal.tip").exists, "The closed tip came back")
    }

    // MARK: Counted outside the app

    @MainActor
    func testCountedOutsideAddsToTheTotalAndToday() throws {
        let app = launchApp()
        app.cardMenu("Alhamdulillah", choose: "Counted outside the app today?")
        let field = app.textFields["outside.count"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        screenshot(app, "outside-count")
        app.element("outside.add").tap()   // nothing typed
        XCTAssertEqual(app.element("outside.problem").label, "Enter a number greater than 0")
        field.tap()
        field.typeText("0")
        app.element("outside.add").tap()
        XCTAssertTrue(app.element("outside.problem").exists)
        app.element("outside.cancel").tap()
        XCTAssertEqual(app.cardTotal("Alhamdulillah"), "0")

        app.cardMenu("Alhamdulillah", choose: "Counted outside the app today?")
        field.tap()
        field.typeText("150")
        app.element("outside.add").tap()
        XCTAssertTrue(app.element("outside.add").waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.cardTotal("Alhamdulillah"), "150")
        app.openCard("Alhamdulillah")
        app.buttons["counter.more"].tap()
        app.tapItem("Today count")
        XCTAssertTrue(app.element("counter.today").waitForExistence(timeout: 5))
        XCTAssertTrue(app.value("counter.today").contains("150"), app.value("counter.today"))
        app.goBack()
        openStatistics(app)
        XCTAssertEqual(app.value("stats.total"), "150")
        XCTAssertEqual(app.value("stats.chartSum"), "150")
    }

    // MARK: Top bar

    @MainActor
    func testTheTopBarOpensSupport() throws {
        let app = launchApp()
        let support = app.element("list.support")
        XCTAssertTrue(support.waitForExistence(timeout: 10))
        let date = app.element("list.hijriDate")
        XCTAssertLessThan(date.frame.maxX, support.frame.minX, "The date and the button overlap")
        support.tap()
        XCTAssertTrue(app.element("support.status").waitForExistence(timeout: 5))
        app.goBack()
        XCTAssertTrue(app.card("Subhan Allah").waitForExistence(timeout: 5))
        // The counter still opens and counts after that.
        app.openCard("Subhan Allah")
        app.count(2)
        XCTAssertEqual(app.value("counter.current"), "2")
    }

    // MARK: Statistics

    @MainActor
    func testStatisticsPage() throws {
        let app = launchApp()
        openStatistics(app)
        XCTAssertEqual(app.value("stats.streak"), "Start your streak today")
        XCTAssertFalse(app.element("stats.bestDay").exists)   // hidden until something is counted
        app.tab("Azkar")
        app.openCard("Subhan Allah")
        app.count(4)
        app.goBack()
        app.openCard("Alhamdulillah")
        app.count(6)
        app.goBack()

        openStatistics(app)
        XCTAssertEqual(app.value("stats.streak"), "1 day")
        XCTAssertEqual(app.value("stats.longest"), "Longest: 1 day")
        XCTAssertEqual(app.value("stats.total"), "10")
        XCTAssertEqual(app.value("stats.milestone"), "90 to go to reach 100")
        XCTAssertEqual(app.value("stats.chartSum"), "10")
        XCTAssertEqual(app.value("stats.chartTitle"), "Last 7 days")
        XCTAssertFalse(app.element("stats.older").isEnabled)   // nothing earlier
        XCTAssertFalse(app.element("stats.newer").isEnabled)
        screenshot(app, "stats-english")

        app.buttons["Weeks"].firstMatch.tap()
        XCTAssertEqual(app.value("stats.chartTitle"), "Last 7 weeks")
        XCTAssertEqual(app.value("stats.chartSum"), "10")
        app.buttons["Months"].firstMatch.tap()
        XCTAssertEqual(app.value("stats.chartTitle"), "Last 7 months")
        app.scrollTo(app.element("stats.yearCount"))
        XCTAssertTrue(app.value("stats.yearCount").hasSuffix(": 10"), app.value("stats.yearCount"))
        app.buttons["Gregorian"].firstMatch.tap()
        XCTAssertTrue(app.value("stats.yearCount").hasSuffix(": 10"), app.value("stats.yearCount"))
        screenshot(app, "stats-english-months")

        // The biggest first; a tap opens its own statistics.
        let first = app.scrollTo(app.element("stats.row"))
        XCTAssertTrue(first.label.contains("Alhamdulillah") && first.label.contains("6"), first.label)
        screenshot(app, "stats-english-bottom")
        first.tap()
        XCTAssertTrue(app.element("stats.detail.total").waitForExistence(timeout: 5))
        XCTAssertEqual(app.value("stats.detail.name"), "Alhamdulillah")
        XCTAssertEqual(app.value("stats.detail.total"), "6")
        XCTAssertEqual(app.value("stats.detail.today"), "6")
        screenshot(app, "stats-english-detail")
        app.element("stats.detail.close").tap()
        XCTAssertTrue(app.element("stats.detail.total").waitForNonExistence(timeout: 5))

        for _ in 0..<3 { app.swipeContentDown() }
        app.element("stats.resetAll").tap()
        app.alerts.firstMatch.buttons["Reset"].tap()
        XCTAssertEqual(app.value("stats.total"), "0")
        XCTAssertEqual(app.value("stats.chartSum"), "0")      // today's counts are reset too (Android)
        XCTAssertEqual(app.value("stats.streak"), "1 day")    // he did count today
        app.tab("Azkar")
        XCTAssertEqual(app.cardTotal("Alhamdulillah"), "0")
        // The More tab no longer has the total.
        app.tab("More")
        XCTAssertTrue(app.element("more.settings").waitForExistence(timeout: 5))
        XCTAssertFalse(app.element("more.total").exists)
    }

    /// A deleted dhikr leaves the total and the list; its taps stay on the chart (Android).
    @MainActor
    func testDeletingADhikrKeepsItsTapsInTheStatistics() throws {
        let app = launchApp()
        app.openCard("Subhan Allah")
        app.count(5)
        app.goBack()
        app.cardMenu("Subhan Allah", choose: "Delete")
        app.alerts.firstMatch.buttons["Delete"].tap()
        XCTAssertFalse(app.card("Subhan Allah").waitForExistence(timeout: 2))
        openStatistics(app)
        XCTAssertEqual(app.value("stats.total"), "0")
        XCTAssertEqual(app.value("stats.chartSum"), "5")
    }

    @MainActor
    func testSupportersSeeTheirWirds() throws {
        let app = launchApp(LaunchOptions(supporter: true))
        app.tab("Wird")   // the ready-made wirds are added when the Wird tab is first opened
        XCTAssertTrue(app.wirdCard("أذكار الصباح").waitForExistence(timeout: 10))
        openStatistics(app)
        app.buttons["Wirds"].firstMatch.tap()
        XCTAssertTrue(app.element("stats.wirdsToday").waitForExistence(timeout: 5))
        XCTAssertFalse(app.element("stats.total").exists)
        XCTAssertTrue(app.value("stats.wirdsToday").hasPrefix("0/"))
        screenshot(app, "stats-wirds")
        let row = app.scrollTo(app.element("stats.row"))
        row.tap()
        XCTAssertTrue(app.element("stats.detail.last").waitForExistence(timeout: 5))
        XCTAssertEqual(app.value("stats.detail.last"), "–")
        app.element("stats.detail.close").tap()

        // Without support there is no switch.
        let free = launchApp()
        openStatistics(free)
        XCTAssertFalse(free.buttons["Wirds"].exists)
    }
}
