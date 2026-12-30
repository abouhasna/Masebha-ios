import XCTest
import StoreKitTest

/// The Wird tab: locked for non-supporters, the full flow for supporters.
final class WirdUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testNonSupportersSeeAPageThatLeadsToSupport() throws {
        let app = launchApp()
        app.tab("Wird")
        let become = app.element("wird.becomeSupporter")
        XCTAssertTrue(become.waitForExistence(timeout: 5))
        XCTAssertFalse(app.element("wird.add").exists)
        become.tap()
        XCTAssertTrue(app.element("support.status").waitForExistence(timeout: 5))
    }

    @MainActor
    func testSupporterBuildsAndCompletesAWird() throws {
        let app = launchApp(LaunchOptions(supporter: true))
        app.tab("Wird")
        // The first visit adds the defaults: My Azkar, then the five from Hisn al-Muslim.
        XCTAssertTrue(app.wirdCard("My Azkar").waitForExistence(timeout: 10))
        XCTAssertTrue(app.wirdCard("أذكار الصباح").exists)

        // A new wird: the form checks everything first.
        app.element("wird.add").tap()
        let save = app.buttons["wird.editor.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        save.tap()
        XCTAssertEqual(app.element("wird.editor.problem").label, "Enter a name for the wird")
        let name = app.field("wird.editor.name")
        name.tap()
        name.typeText("Test wird")
        save.tap()
        XCTAssertEqual(app.element("wird.editor.problem").label, "Fill in the text and target of every zikr")
        app.field("wird.editor.zikr").tap()
        app.field("wird.editor.zikr").typeText("One")
        app.field("wird.editor.target").tap()
        app.field("wird.editor.target").typeText("2")
        app.buttons["wird.editor.addRow"].tap()
        app.field("wird.editor.zikr", at: 1).tap()
        app.field("wird.editor.zikr", at: 1).typeText("Two")
        app.field("wird.editor.target", at: 1).tap()
        app.field("wird.editor.target", at: 1).typeText("1")
        save.tap()
        XCTAssertTrue(app.scrollTo(app.wirdCard("Test wird")).exists)
        XCTAssertEqual(app.wirdStatus("Test wird"), "Not started")

        // Through the wird: a zikr that reaches its target moves on to the next one.
        app.openWird("Test wird")
        XCTAssertEqual(app.value("wird.session.position"), "1 / 2")
        XCTAssertEqual(app.value("counter.target"), "/ 2")
        app.element("counter.textWindow").tap()   // taps on the text count too
        XCTAssertEqual(app.value("counter.current"), "1")
        app.element("counter.current").tap()
        XCTAssertEqual(app.value("wird.session.position"), "2 / 2")
        XCTAssertEqual(app.value("counter.current"), "0")
        app.element("counter.current").tap()   // the last zikr: the wird is done
        XCTAssertTrue(app.element("wird.completed").waitForExistence(timeout: 3))
        // The screen closes by itself and the list shows the wird as done.
        XCTAssertTrue(app.element("wird.add").waitForExistence(timeout: 6))
        XCTAssertEqual(app.wirdStatus("Test wird"), "Done")
    }

    @MainActor
    func testSkipResetAndProgressSurviveLeavingTheScreen() throws {
        let app = launchApp(LaunchOptions(supporter: true))
        app.tab("Wird")
        XCTAssertTrue(app.wirdCard("My Azkar").waitForExistence(timeout: 10))
        app.openWird("My Azkar")   // the 7 starter adhkar, 33 / 100 each
        XCTAssertEqual(app.value("wird.session.position"), "1 / 7")
        app.count(3)
        app.buttons["wird.skip"].tap()
        XCTAssertEqual(app.value("wird.session.position"), "2 / 7")
        app.goBack()
        XCTAssertEqual(app.wirdStatus("My Azkar"), "In progress")

        // Same day: the progress is kept.
        app.openWird("My Azkar")
        XCTAssertEqual(app.value("wird.session.position"), "2 / 7")   // opens on the first pending zikr
        app.element("counter.previous").tap()
        XCTAssertEqual(app.value("counter.current"), "3")   // the skipped zikr kept its count

        // Reset from the menu: back to the start.
        app.buttons["counter.more"].tap()
        app.tapItem("Restart the wird")
        app.tapItem("Reset")
        XCTAssertEqual(app.value("wird.session.position"), "1 / 7")
        XCTAssertEqual(app.value("counter.current"), "0")
        app.goBack()
        XCTAssertEqual(app.wirdStatus("My Azkar"), "Not started")
    }

    // MARK: Reorder azkar and daily reminder (⋮ menu, Android 2026-11-23)

    @MainActor
    func testReorderingAWirdsAzkarChangesItsOrder() throws {
        let app = launchApp(LaunchOptions(supporter: true))
        app.tab("Wird")
        XCTAssertTrue(app.wirdCard("My Azkar").waitForExistence(timeout: 10))

        // Cancel changes nothing.
        app.wirdMenu("My Azkar", choose: "Reorder azkar")
        let save = app.buttons["wird.reorder.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        let rows = app.descendants(matching: .any).matching(identifier: "wird.reorder.row")
        XCTAssertEqual(rows.firstMatch.label, "Subhan Allah")
        app.buttons["wird.reorder.cancel"].tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))

        // Drag the first zikr below the third, then save.
        app.wirdMenu("My Azkar", choose: "Reorder azkar")
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        dragFirstRow(app, rows: rows, below: 2)
        let newFirst = rows.firstMatch.label
        XCTAssertNotEqual(newFirst, "Subhan Allah", "The zikr did not move")
        save.tap()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))

        // The wird now starts with the new first zikr.
        app.openWird("My Azkar")
        XCTAssertEqual(app.value("wird.session.position"), "1 / 7")
        XCTAssertEqual(app.staticTexts["counter.dhikrText"].firstMatch.label, newFirst)
    }

    /// Drags the first row by its ≡ handle (or the row itself) below row `index`; tries twice.
    @MainActor
    private func dragFirstRow(_ app: XCUIApplication, rows: XCUIElementQuery, below index: Int) {
        let before = rows.firstMatch.label
        for _ in 0..<2 {
            let handles = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reorder'"))
            let start = handles.count > index ? handles.element(boundBy: 0) : rows.element(boundBy: 0)
            let target = handles.count > index ? handles.element(boundBy: index) : rows.element(boundBy: index)
            start.press(forDuration: 0.8, thenDragTo: target, withVelocity: .slow, thenHoldForDuration: 0.6)
            if rows.firstMatch.label != before { return }
        }
    }

    @MainActor
    func testAWirdReminderIsSetShownInTheMenuAndTurnedOff() throws {
        let app = launchApp(LaunchOptions(supporter: true))
        app.tab("Wird")
        XCTAssertTrue(app.wirdCard("My Azkar").waitForExistence(timeout: 10))

        app.wirdMenu("My Azkar", choose: "Daily reminder")
        let save = app.buttons["wird.reminder.save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["wird.reminder.off"].exists)   // nothing to turn off yet
        save.tap()   // 08:00, the default time
        app.allowSystemAlertIfShown()
        XCTAssertTrue(save.waitForNonExistence(timeout: 15), "The reminder was not saved")

        // The menu shows the time; Turn off removes it.
        app.wirdMenu("My Azkar", choose: "Daily reminder: 08:00")
        let off = app.buttons["wird.reminder.off"]
        // On the smallest iPhone the button is under the edge of the half-height window: pull it up.
        if !off.waitForExistence(timeout: 5) {
            app.navigationBars["Daily reminder"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)))
        }
        XCTAssertTrue(off.waitForExistence(timeout: 5))
        off.tap()
        XCTAssertTrue(off.waitForNonExistence(timeout: 10))
        app.wirdMenu("My Azkar", choose: "Daily reminder")
        XCTAssertTrue(save.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["wird.reminder.off"].exists)
        app.buttons["wird.reminder.cancel"].tap()
    }

    /// A tap on a wird's reminder opens that wird (simulated: a test cannot tap a real notification).
    @MainActor
    func testTappingAWirdReminderOpensThatWird() throws {
        let app = launchApp(LaunchOptions(supporter: true, openWird: "أذكار المساء"))
        XCTAssertTrue(app.element("counter.current").waitForExistence(timeout: 15), "The wird did not open")
        XCTAssertEqual(app.value("wird.session.position"), "1 / 22")
        app.goBack()
        XCTAssertTrue(app.wirdCard("أذكار المساء").waitForExistence(timeout: 5))   // the Wird tab
    }

    @MainActor
    func testAWirdReminderTappedAfterSupportEndedShowsTheSupportPage() throws {
        let app = launchApp(LaunchOptions(openWird: "أذكار المساء"))
        XCTAssertTrue(app.element("wird.becomeSupporter").waitForExistence(timeout: 15))
        XCTAssertFalse(app.element("counter.current").exists)
    }
}

/// Buying in the Simulator through Apple's local test store (StoreKit/Supporter.storekit).
final class SupportUITests: XCTestCase {
    private var session: SKTestSession?

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Apple's local test store works on CI since iOS 27.2; the older simulators' one returns no products.
        guard #available(iOS 27.0, *) else { throw XCTSkip("No local StoreKit test store on this simulator") }
        let url = try XCTUnwrap(Bundle(for: SupportUITests.self).url(forResource: "Supporter", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: url)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        self.session = session
    }

    /// The Simulator keeps a test purchase: without this, the tests that follow start as a supporter.
    override func tearDown() {
        session?.clearTransactions()
        session = nil
    }

    @MainActor
    func testSubscribingUnlocksEverythingAndSurvivesARelaunch() throws {
        let app = launchApp()
        app.openSupport()
        let buy = app.buttons["support.buyMonthly"]
        XCTAssertTrue(buy.waitForExistence(timeout: 20), "The products did not load")
        XCTAssertFalse(app.element("support.manage").exists)
        XCTAssertFalse(app.buttons["support.buyOnce"].exists)   // only the monthly support is sold
        screenshot(app, "S01-support-before")
        // The pictures of the wird and the widgets, then the purchase options under them.
        app.scrollTo(app.element("support.showcase.widgets"))
        screenshot(app, "S01b-support-pictures")
        app.scrollTo(buy)
        buy.tap()
        app.allowSystemAlertIfShown()
        let thanks = app.alerts["Thank you for your support"]
        XCTAssertTrue(thanks.waitForExistence(timeout: 20), "No confirmation of the purchase")
        screenshot(app, "S02-thank-you")
        thanks.buttons.firstMatch.tap()
        XCTAssertEqual(app.value("support.status"), "You are a supporter. Thank you!")
        screenshot(app, "S03-support-after")

        app.tab("Wird")
        XCTAssertTrue(app.element("wird.add").waitForExistence(timeout: 10))

        // Next launch (no network needed): still a supporter.
        relaunch(app)
        app.tab("Wird")
        XCTAssertTrue(app.element("wird.add").waitForExistence(timeout: 10))
    }

    @MainActor
    func testMonthlySupportShowsManageSubscription() throws {
        let app = launchApp()
        app.openSupport()
        let buy = app.buttons["support.buyMonthly"]
        XCTAssertTrue(buy.waitForExistence(timeout: 20), "The products did not load")
        app.scrollTo(buy)
        buy.tap()
        app.allowSystemAlertIfShown()
        XCTAssertTrue(app.alerts["Thank you for your support"].waitForExistence(timeout: 20))
        app.alerts.firstMatch.buttons.firstMatch.tap()
        XCTAssertTrue(app.element("support.manage").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["support.buyMonthly"].isEnabled)   // already subscribed
    }
}
