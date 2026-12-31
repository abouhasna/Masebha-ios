import XCTest
import StoreKitTest

/// Walks through every screen and state and saves numbered screenshots for the owner's review.
/// Arabic first ("A…"), with a shorter English set ("E…").
final class VisualTourTests: XCTestCase {
    /// The local test store, so the Support screen shows prices (the tour never buys).
    private var session: SKTestSession?

    override func setUpWithError() throws {
        continueAfterFailure = false
        if let url = Bundle(for: VisualTourTests.self).url(forResource: "Supporter", withExtension: "storekit") {
            session = try? SKTestSession(contentsOf: url)
            session?.resetToDefaultState()
            session?.disableDialogs = true
            session?.clearTransactions()
        }
    }

    // MARK: Arabic

    @MainActor
    func testA1ArabicFirstLaunch() throws {
        let app = launchApp(LaunchOptions(language: nil))
        XCTAssertTrue(app.element("language.arabic").waitForExistence(timeout: 10))
        screenshot(app, "A01-language-picker")
        app.element("language.arabic").tap()
        XCTAssertTrue(app.card("سبحان الله").waitForExistence(timeout: 10))
        screenshot(app, "A02-first-launch-list")
    }

    @MainActor
    func testA2ArabicListAndEditing() throws {
        let app = launchApp(LaunchOptions(language: "ar", demoData: true))
        XCTAssertTrue(app.card("سبحان الله").waitForExistence(timeout: 10))
        screenshot(app, "A03-list-with-last-opened-labels")

        app.card("سبحان الله").buttons.matching(identifier: "card.menu").firstMatch.tap()
        XCTAssertTrue(app.buttons["ترتيب"].waitForExistence(timeout: 5))
        screenshot(app, "A04-card-menu")
        app.tapItem("ترتيب")
        XCTAssertTrue(app.buttons["list.doneReordering"].waitForExistence(timeout: 5))
        screenshot(app, "A05-reorder-mode")
        app.buttons["list.doneReordering"].tap()

        app.element("list.add").tap()
        XCTAssertTrue(app.buttons["editor.save"].waitForExistence(timeout: 5))
        screenshot(app, "A06-add-sheet")
        app.buttons["editor.save"].tap()
        XCTAssertTrue(app.element("editor.problem").waitForExistence(timeout: 5))
        screenshot(app, "A07-add-sheet-error")
        app.buttons["editor.cancel"].tap()

        app.cardMenu("الحمد لله", choose: "تعديل")
        XCTAssertTrue(app.buttons["editor.save"].waitForExistence(timeout: 5))
        screenshot(app, "A08-edit-sheet")
        app.buttons["editor.cancel"].tap()

        app.cardMenu("الحمد لله", choose: "سبّحت اليوم خارج التطبيق؟")
        XCTAssertTrue(app.element("outside.add").waitForExistence(timeout: 5))
        screenshot(app, "A08b-counted-outside")
        app.element("outside.cancel").tap()

        app.cardMenu("الحمد لله", choose: "حذف")
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        screenshot(app, "A09-delete-confirmation")
        app.alerts.firstMatch.buttons["الغاء"].tap()
        // The list still answers after the dialog (on the folded iPhone Duo the next query timed out:
        // this tells a stuck app from a slow search for the long dhikr below).
        XCTAssertTrue(app.card("الحمد لله").waitForExistence(timeout: 10), "The list stopped answering")
        screenshot(app, "A09b-after-delete-cancelled")

        app.scrollToCard(ayatAlKursi)
        screenshot(app, "A10-list-bottom-long-dhikr")
    }

    @MainActor
    func testA3ArabicCounter() throws {
        let app = launchApp(LaunchOptions(language: "ar", skipCoachMark: false, demoData: true))
        XCTAssertTrue(app.card("الله أكبر").waitForExistence(timeout: 10))
        app.openCard("الله أكبر")
        XCTAssertTrue(app.element("counter.coachMark").waitForExistence(timeout: 5))
        screenshot(app, "A11-coach-mark")
        app.element("counter.coachMark").tap()

        app.count(12)
        screenshot(app, "A12-counter")

        app.buttons["counter.more"].tap()
        XCTAssertTrue(app.buttons["عدد اليوم"].waitForExistence(timeout: 5))
        screenshot(app, "A13-counter-menu")
        app.tapItem("عدد اليوم")
        XCTAssertTrue(app.element("counter.today").waitForExistence(timeout: 5))
        screenshot(app, "A14-today-and-session")

        app.buttons["counter.more"].tap()
        app.tapItem("تصفير")
        XCTAssertTrue(app.buttons["تصفير الكل"].waitForExistence(timeout: 5))
        screenshot(app, "A15-reset-dialog")
        app.dismissPopover(cancelLabel: "الغاء")

        app.buttons["counter.more"].tap()
        app.tapItem("تعديل المؤقت")
        XCTAssertTrue(app.element("timer.value").waitForExistence(timeout: 5))
        screenshot(app, "A16-timer-manual")
        app.buttons["تلقائي"].firstMatch.tap()
        XCTAssertTrue(app.element("timer.tapHere").waitForExistence(timeout: 5))
        screenshot(app, "A17-timer-auto")
        for _ in 0..<4 { app.element("timer.tapHere").tap() }
        XCTAssertTrue(app.element("timer.autoResult").waitForExistence(timeout: 5))
        screenshot(app, "A18-timer-auto-result")
        app.buttons["timer.start"].tap()
        sleep(2)
        screenshot(app, "A19-timer-running")
        app.buttons["counter.timer"].tap()

        app.buttons["counter.power"].tap()
        XCTAssertTrue(app.element("counter.powerClose").waitForExistence(timeout: 5))
        screenshot(app, "A20-power-mode")
        app.element("counter.powerClose").tap()
    }

    @MainActor
    func testA4ArabicLongDhikr() throws {
        let app = launchApp(LaunchOptions(language: "ar", demoData: true))
        XCTAssertTrue(app.card("سبحان الله").waitForExistence(timeout: 10))
        let medium = "سبحان الله وبحمده سبحان الله العظيم"

        // The text has priority. Step 2: a long text keeps the user's size; the ring is smaller.
        app.openCard(mediumLongDhikr)
        screenshot(app, "A21-long-text-full-size-smaller-ring")
        app.goBack()

        // Step 3: a very long text switches to the small size and gets all the room the
        // minimum ring leaves; it scrolls inside its window.
        app.openCard(ayatAlKursi)
        screenshot(app, "A22-very-long-text-small-size")
        app.element("counter.textWindow").swipeUp()
        screenshot(app, "A23-very-long-text-scrolled")
        app.goBack()

        // Hardest case: biggest font + the extra "today" row.
        app.openSettings(moreLabel: "المزيد")
        app.element("settings.fontSize").tap()
        app.tapItem("كبير جداً")
        app.tab("الأذكار")
        // The list is still scrolled down to the last card opened, and the helper only scrolls down:
        // back up until the card shows (slowly, not to fly past it).
        let mediumCard = app.card(medium)
        for _ in 0..<6 where !(mediumCard.exists && mediumCard.isHittable) { app.swipeDown(velocity: .slow) }
        app.openCard(medium)
        app.buttons["counter.more"].tap()
        app.tapItem("عدد اليوم")
        XCTAssertTrue(app.element("counter.today").waitForExistence(timeout: 5))
        screenshot(app, "A24-huge-font-today-row")
        app.goBack()
        app.openCard(mediumLongDhikr)
        screenshot(app, "A25-huge-font-long-text")
        app.goBack()
        app.openCard(ayatAlKursi)
        screenshot(app, "A26-huge-font-very-long-text")
        app.count(3)
        XCTAssertEqual(app.value("counter.total"), "10")
    }

    @MainActor
    func testA5ArabicSettingsScreens() throws {
        let app = launchApp(LaunchOptions(language: "ar", demoData: true))
        XCTAssertTrue(app.card("سبحان الله").waitForExistence(timeout: 10))
        app.tab("الإحصائيات")
        XCTAssertTrue(app.element("stats.total").waitForExistence(timeout: 5))
        screenshot(app, "A26b-statistics")
        app.swipeContentUp()
        screenshot(app, "A26c-statistics-bottom")
        for _ in 0..<2 { app.swipeContentDown() }
        app.buttons["أشهر"].firstMatch.tap()
        app.scrollTo(app.element("stats.yearCount"))
        screenshot(app, "A26d-statistics-months")
        app.scrollTo(app.element("stats.row")).tap()
        XCTAssertTrue(app.element("stats.detail.total").waitForExistence(timeout: 5))
        screenshot(app, "A26e-statistics-of-a-dhikr")
        app.element("stats.detail.close").tap()
        app.tab("المزيد")
        XCTAssertTrue(app.element("more.settings").waitForExistence(timeout: 5))
        screenshot(app, "A27-more-tab")
        app.element("more.settings").tap()
        screenshot(app, "A28-settings-top")
        app.swipeContentUp()
        screenshot(app, "A29-settings-middle")
        app.swipeContentUp()
        app.swipeContentUp()
        screenshot(app, "A30-settings-bottom")

        let vibration = app.element("settings.tapVibration")
        for _ in 0..<4 where !(vibration.exists && vibration.isHittable) { app.swipeContentDown() }
        vibration.tap()
        screenshot(app, "A31-vibration-durations")
        app.goBack()
        app.swipeContentDown()
        app.swipeContentDown()
        app.swipeContentDown()

        app.element("settings.theme").tap()
        XCTAssertTrue(app.element("theme.theme3").waitForExistence(timeout: 5))
        screenshot(app, "A32-themes")
        app.element("theme.theme6").tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        screenshot(app, "A33-locked-theme")
        app.alerts.firstMatch.buttons.firstMatch.tap()
        app.element("theme.theme3").tap()

        app.element("settings.font").tap()
        XCTAssertTrue(app.element("font.cairo").waitForExistence(timeout: 5))
        screenshot(app, "A34-fonts")
        app.goBack()

        app.setSwitch("settings.goalMode", on: true)
        screenshot(app, "A34b-settings-goal-mode")

        app.element("settings.colors").tap()
        // On iPhone Duo's wide inner screen the preview is bigger and Save starts below the fold.
        let save = app.element("colors.save")
        var swipes = 0
        while !save.waitForExistence(timeout: 5) && swipes < 3 {
            app.swipeContentUp()
            swipes += 1
        }
        XCTAssertTrue(save.exists)
        screenshot(app, "A35-colors-main")
        for _ in 0..<swipes { app.swipeContentDown() }
        app.buttons["التسبيح"].firstMatch.tap()
        screenshot(app, "A36-colors-counter")
        app.goBack()

        app.element("settings.reminder").tap()
        XCTAssertTrue(app.element("reminder.save").waitForExistence(timeout: 5))
        screenshot(app, "A37-reminder")
        app.goBack()

        app.tab("الأوراد")
        screenshot(app, "A38-wird-locked")
        app.tab("الأذكار")
        XCTAssertTrue(app.card("سبحان الله").waitForExistence(timeout: 5))
        screenshot(app, "A39-list-green-theme")
        app.openCard("سبحان الله")
        app.count(5)
        screenshot(app, "A40-counter-green-theme")
        app.goBack()

        // Reorder mode on a light theme: the ≡ handles use the card's text color.
        app.cardMenu("الحمد لله", choose: "ترتيب")
        XCTAssertTrue(app.buttons["list.doneReordering"].waitForExistence(timeout: 5))
        screenshot(app, "A45-reorder-mode-green-theme")
        app.buttons["list.doneReordering"].tap()

        // White theme.
        app.tab("المزيد")   // still on Settings
        let themeRow = app.element("settings.theme")
        if !themeRow.waitForExistence(timeout: 3) || !themeRow.isHittable {
            app.swipeContentDown()
            app.swipeContentDown()
        }
        themeRow.tap()
        app.element("theme.theme2").tap()
        app.tab("الأذكار")
        XCTAssertTrue(app.card("سبحان الله").waitForExistence(timeout: 5))
        screenshot(app, "A46-list-white-theme")

        // The statistics of one dhikr on a light theme: its bar and "Close".
        app.tab("الإحصائيات")
        app.scrollTo(app.element("stats.row")).tap()
        XCTAssertTrue(app.element("stats.detail.total").waitForExistence(timeout: 5))
        screenshot(app, "A46b-statistics-of-a-dhikr-white-theme")
        app.buttons["stats.detail.close"].tap()
    }

    /// The menus and questions on the white theme: their icons and "Cancel" must show there too.
    @MainActor
    func testA5bArabicWhiteThemeDialogs() throws {
        let app = launchApp(LaunchOptions(language: "ar", demoData: true))
        XCTAssertTrue(app.card("سبحان الله").waitForExistence(timeout: 10))
        app.openSettings(moreLabel: "المزيد")
        app.element("settings.theme").tap()
        app.element("theme.theme2").tap()
        app.tab("الأذكار")
        let card = app.card("سبحان الله")
        XCTAssertTrue(card.waitForExistence(timeout: 5))
        card.buttons.matching(identifier: "card.menu").firstMatch.tap()
        XCTAssertTrue(app.buttons["ترتيب"].waitForExistence(timeout: 5))
        screenshot(app, "A46c-card-menu-white-theme")
        app.tapItem("حذف")
        let cancel = app.alerts.firstMatch.buttons["الغاء"]
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        screenshot(app, "A46d-delete-confirmation-white-theme")
        cancel.tap()
        app.tab("الإحصائيات")
        app.scrollTo(app.element("stats.resetAll")).tap()
        XCTAssertTrue(cancel.waitForExistence(timeout: 5))
        screenshot(app, "A46g-reset-all-white-theme")
        cancel.tap()
        app.tab("الأذكار")
        app.openCard("سبحان الله")
        app.count(3)
        app.buttons["counter.more"].tap()
        XCTAssertTrue(app.buttons["تصفير"].waitForExistence(timeout: 5))
        screenshot(app, "A46e-counter-menu-white-theme")
        app.tapItem("تصفير")
        XCTAssertTrue(app.buttons["تصفير الكل"].waitForExistence(timeout: 5))
        screenshot(app, "A46f-reset-dialog-white-theme")
    }

    /// Temporary: on an iPad, a finger in the middle of the page (not on the window's edge).
    @MainActor
    private func fullPicture(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = name
        picture.lifetime = .keepAlways
        add(picture)
    }

    @MainActor
    private func scrollSettings(_ language: String, more: String) {
        let app = launchApp(LaunchOptions(language: language, systemLanguage: language))
        app.openSettings(moreLabel: more)
        XCTAssertTrue(app.element("settings.theme").waitForExistence(timeout: 10))
        fullPicture("P-\(language)-0-top")
        // A drag from one row to another, like a finger.
        let from = app.element("settings.reminder").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let to = app.element("settings.theme").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.05, thenDragTo: to)
        sleep(2)
        fullPicture("P-\(language)-1-dragged")
        for _ in 0..<4 { app.collectionViews.firstMatch.swipeUp() }
        sleep(2)
        fullPicture("P-\(language)-2-swiped")
        XCTAssertTrue(app.element("settings.language").exists, "Settings did not scroll to its end")
    }

    @MainActor
    func testPadArabicSettingsScroll() throws { scrollSettings("ar", more: "المزيد") }

    @MainActor
    func testPadEnglishSettingsScroll() throws { scrollSettings("en", more: "More") }

    @MainActor
    func testPadHomeStopsTheTimer() throws {
        let app = launchApp()
        app.openCard("Subhan Allah")
        app.buttons["counter.timer"].tap()
        sleep(2)
        fullPicture("P-timer-0-running")
        let before = app.value("counter.total")
        XCUIDevice.shared.press(.home)
        for second in [2, 8] {
            sleep(second == 2 ? 2 : 6)
            fullPicture("P-timer-1-home-\(second)s-state\(app.state.rawValue)")
        }
        app.activate()
        sleep(2)
        fullPicture("P-timer-2-back")
        let note = XCTAttachment(string: "before \(before), after \(app.value("counter.total")), timer \(app.buttons["counter.timer"].value ?? "-")")
        note.name = "P-timer-note"
        note.lifetime = .keepAlways
        add(note)
    }

    @MainActor
    func testPadArabicSystemEnglishApp() throws {
        let app = launchApp(LaunchOptions(language: nil, systemLanguage: "ar"))
        XCTAssertTrue(app.element("language.english").waitForExistence(timeout: 20))
        app.element("language.english").tap()
        app.openSettings()
        XCTAssertTrue(app.element("settings.theme").waitForExistence(timeout: 10))
        fullPicture("P-back-settings")
        let tree = XCTAttachment(string: app.navigationBars.firstMatch.debugDescription)
        tree.name = "P-back-elements"
        tree.lifetime = .keepAlways
        add(tree)
        app.tab("Azkar")
        app.openCard("Subhan Allah")
        fullPicture("P-back-counter")
    }

    @MainActor
    func testA6ArabicSupporterThemes() throws {
        let app = launchApp(LaunchOptions(language: "ar", supporter: true, demoData: true))
        XCTAssertTrue(app.card("سبحان الله").waitForExistence(timeout: 10))
        for (theme, font, name) in [("theme8", "reemkufi", "A41"), ("theme9", "cairo", "A43")] {
            app.openSettings(moreLabel: "المزيد")
            app.element("settings.theme").tap()
            app.element("theme.\(theme)").tap()
            app.element("settings.font").tap()
            app.element("font.\(font)").tap()
            app.tab("الأذكار")
            XCTAssertTrue(app.card("سبحان الله").waitForExistence(timeout: 5))
            screenshot(app, "\(name)-list-\(theme)-\(font)")
            app.openCard("سبحان الله")
            app.count(9)
            let counterName = name == "A41" ? "A42" : "A44"
            screenshot(app, "\(counterName)-counter-\(theme)-\(font)")
            app.goBack()
            app.tab("المزيد")
            app.goBack()
        }
        app.tab("الأذكار")
        app.cardMenu("الحمد لله", choose: "ترتيب")
        XCTAssertTrue(app.buttons["list.doneReordering"].waitForExistence(timeout: 5))
        screenshot(app, "A47-reorder-mode-theme9")
    }

    @MainActor
    func testA7ArabicWirdForSupporters() throws {
        let app = launchApp(LaunchOptions(language: "ar", supporter: true, demoData: true))
        app.tab("الأوراد")
        XCTAssertTrue(app.wirdCard("أذكار الصباح").waitForExistence(timeout: 10))
        screenshot(app, "A48-wird-list-defaults")

        app.openWird("أذكار الصباح")
        screenshot(app, "A49-wird-session-first-zikr")
        app.element("counter.current").tap()   // target 1: moves on to the next zikr
        screenshot(app, "A50-wird-session-next-zikr")
        app.count(2)
        screenshot(app, "A51-wird-session-counting")
        app.buttons["counter.more"].tap()
        XCTAssertTrue(app.buttons["إعادة الورد من البداية"].waitForExistence(timeout: 5))
        screenshot(app, "A52-wird-session-menu")
        app.tapItem("إعادة الورد من البداية")
        screenshot(app, "A53-wird-reset-dialog")
        app.dismissPopover(cancelLabel: "الغاء")
        app.goBack()
        screenshot(app, "A54-wird-list-in-progress")

        app.wirdMenu("أذكار الصباح", choose: "تعديل")
        XCTAssertTrue(app.buttons["wird.editor.save"].waitForExistence(timeout: 5))
        screenshot(app, "A55-wird-editor")
        app.buttons["wird.editor.cancel"].tap()

        app.element("wird.add").tap()
        XCTAssertTrue(app.buttons["wird.editor.save"].waitForExistence(timeout: 5))
        app.buttons["wird.editor.save"].tap()
        screenshot(app, "A56-wird-new-with-error")
        app.buttons["wird.editor.cancel"].tap()

        app.wirdMenu("أذكاري", choose: "ترتيب")
        XCTAssertTrue(app.buttons["list.doneReordering"].waitForExistence(timeout: 5))
        screenshot(app, "A57-wird-reorder-mode")
        app.buttons["list.doneReordering"].tap()

        // A small wird to show the "completed" moment.
        app.element("wird.add").tap()
        app.field("wird.editor.name").tap()
        app.field("wird.editor.name").typeText("Short wird")
        app.field("wird.editor.zikr").tap()
        app.field("wird.editor.zikr").typeText("Subhan Allah")
        app.field("wird.editor.target").tap()
        app.field("wird.editor.target").typeText("1")
        app.buttons["wird.editor.save"].tap()
        app.openWird("Short wird")
        app.element("counter.current").tap()
        screenshot(app, "A58-wird-completed")   // at once: the message closes after about a second
        XCTAssertTrue(app.element("wird.add").waitForExistence(timeout: 6))
        screenshot(app, "A59-wird-list-done")

        app.tab("الإحصائيات")
        app.buttons.matching(NSPredicate(format: "label == 'الأوراد' AND NOT (identifier BEGINSWITH 'tab')"))
            .allElementsBoundByIndex.first { $0.frame.midY < app.frame.midY }?.tap()
        XCTAssertTrue(app.element("stats.wirdsToday").waitForExistence(timeout: 5))
        screenshot(app, "A59b-statistics-wirds")
    }

    /// The picture App Store Connect asks for with the subscription ("Review Screenshot"): the
    /// monthly support with its price and terms, as sold.
    @MainActor
    func testA9SubscriptionForAppleReview() throws {
        let app = launchApp(LaunchOptions(demoData: true))
        app.openSupport()
        let buy = app.buttons["support.buyMonthly"]
        XCTAssertTrue(buy.waitForExistence(timeout: 20), "The products did not load")
        XCTAssertFalse(app.buttons["support.buyOnce"].exists)
        app.scrollTo(buy)
        for _ in 0..<3 { app.swipeContentUp() }   // the end of the page: the button and the terms together
        XCTAssertTrue(buy.isHittable)
        sleep(1)
        screenshot(app, "A69-subscription-review")
    }

    @MainActor
    func testA8ArabicSupportAndBackup() throws {
        let app = launchApp(LaunchOptions(language: "ar", demoData: true))
        XCTAssertTrue(app.card("سبحان الله").waitForExistence(timeout: 10))
        app.openSupport(moreLabel: "المزيد")
        _ = app.buttons["support.buyMonthly"].waitForExistence(timeout: 15)
        screenshot(app, "A60-support-screen")
        app.swipeContentUp()
        screenshot(app, "A61-support-pictures")
        app.swipeContentUp()
        screenshot(app, "A61b-support-pictures-lower")
        app.swipeContentUp()
        screenshot(app, "A61c-support-screen-bottom")
        app.goBack()

        app.element("more.settings").tap()
        let export = app.element("settings.export")
        app.swipeUpUntil(export)
        screenshot(app, "A62-settings-backup")
        export.tap()
        sleep(2)
        screenshot(app, "A63-backup-share-sheet")
    }

    @MainActor
    func testA9ArabicPopupsRatingAndSharing() throws {
        // A new user: the static welcome, once.
        let app = launchApp(LaunchOptions(language: "ar", popups: true))
        XCTAssertTrue(app.element("popup").waitForExistence(timeout: 10))
        screenshot(app, "A64-welcome")
        app.element("popup.button").tap()

        // The 13th launch: the Telegram invitation.
        let invited = launchApp(LaunchOptions(language: "ar", launchCount: 13))
        XCTAssertTrue(invited.element("popup").waitForExistence(timeout: 10))
        screenshot(invited, "A68-telegram-invitation")

        // An announcement (a sample document shaped like the real Firestore one).
        let announced = launchApp(LaunchOptions(language: "ar", announcement: true))
        XCTAssertTrue(announced.element("popup").waitForExistence(timeout: 10))
        screenshot(announced, "A65-announcement")
        announced.element("popup.close").tap()

        announced.tab("المزيد")
        announced.swipeUpUntil(announced.element("more.share"))
        screenshot(announced, "A66-more-rate-share")
        announced.element("more.share").tap()
        sleep(2)
        screenshot(announced, "A67-share-sheet")
    }

    // MARK: English

    @MainActor
    func testEnglishTour() throws {
        let app = launchApp(LaunchOptions(language: "en", demoData: true))
        XCTAssertTrue(app.card("Subhan Allah").waitForExistence(timeout: 10))
        screenshot(app, "E01-list")
        app.openCard("Subhan Allah")
        app.count(12)
        screenshot(app, "E02-counter")
        app.buttons["counter.more"].tap()
        XCTAssertTrue(app.buttons["Today count"].waitForExistence(timeout: 5))
        screenshot(app, "E03-counter-menu")
        app.tapItem("Today count")
        app.goBack()
        app.openCard(ayatAlKursi)
        screenshot(app, "E04-long-dhikr")
        app.goBack()
        app.openSettings()
        screenshot(app, "E05-settings")
        app.goBack()
        screenshot(app, "E06-more")
    }
}
