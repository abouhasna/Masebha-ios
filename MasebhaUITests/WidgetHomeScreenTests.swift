import XCTest

/// The real widget on the Simulator's Home Screen: adds it the way a user does, taps its ring and
/// measures how long each tap takes to show. A widget tap once took seconds (it started the whole
/// app); this is the proof that it does not anymore.
///
/// It drives iOS's own screens (the widget gallery), which change between iOS versions, so it runs
/// only on demand: gh workflow run ios.yml -f widget_test=true.
final class WidgetHomeScreenTests: XCTestCase {
    /// iOS's Home Screen.
    @MainActor
    private var springboard: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }

    override func setUpWithError() throws {
        continueAfterFailure = false
        try XCTSkipIf(ProcessInfo.processInfo.environment["WIDGET_TEST"] == nil, "Only in the widget test run")
    }

    @MainActor
    func testAWidgetTapCountsAtOnce() throws {
        let app = launchApp(LaunchOptions(supporter: true))
        XCTAssertTrue(app.card("Subhan Allah").waitForExistence(timeout: 15))
        XCUIDevice.shared.press(.home)   // the app writes what the widgets show
        sleep(3)
        app.terminate()                  // closed: the widget must count without it
        sleep(1)

        try addSmallWidget()
        note("added")

        let ring = springboard.buttons
            .matching(NSPredicate(format: "identifier == 'widget.count' OR label CONTAINS 'Today'")).firstMatch
        XCTAssertTrue(ring.waitForExistence(timeout: 15), "The widget's button is not on the Home Screen")
        XCTAssertEqual(count(ring), 0)
        ring.tap()   // the first tap starts the widget's own process
        var times: [TimeInterval] = [waitForCount(1, ring)]
        for expected in 2...8 {
            ring.tap()
            times.append(waitForCount(expected, ring))
        }
        note("counted")
        let text = times.map { String(format: "%.2f s", $0) }.joined(separator: ", ")
        let attachment = XCTAttachment(string: "From the tap to the new number: \(text)")
        attachment.name = "widget-tap-times"
        attachment.lifetime = .keepAlways
        add(attachment)
        print("WIDGET TAP TIMES: \(text)")

        XCTAssertNotEqual(app.state, .runningForeground)
        XCTAssertNotEqual(app.state, .runningBackground, "A widget tap started the app")
        XCTAssertLessThan(times.dropFirst().max() ?? 99, 1.5, "Widget taps are slow: \(text)")

        // The app shows the widget's counts.
        let again = launchApp(LaunchOptions(reset: false, language: nil))
        XCTAssertTrue(again.card("Subhan Allah").waitForExistence(timeout: 15))
        XCTAssertEqual(again.cardTotal("Subhan Allah"), "8")
    }

    // MARK: iOS's screens

    @MainActor
    private func addSmallWidget() throws {
        let icon = springboard.icons.matching(NSPredicate(format: "label IN {'Tasbeeh', 'تسبيح'}")).firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 10), "The app's icon is not on this page")
        icon.press(forDuration: 1.3)
        note("icon-menu")
        try tapFirst(["Edit Home Screen"])
        sleep(1)
        note("jiggle")
        try tapFirst(["Edit"])
        sleep(1)
        try tapFirst(["Add Widget"])
        sleep(2)
        note("gallery")
        // Not the App Library's search box, which older iOS versions list too (off the screen).
        let search = springboard.searchFields
            .matching(NSPredicate(format: "identifier != 'dewey-search-field'")).firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10), "No search in the widget gallery")
        search.tap()
        search.typeText("Tasbeeh")
        sleep(2)
        note("gallery-search")
        let result = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH 'Tasbeeh' AND elementType IN {%lu, %lu, %lu}",
                                  XCUIElement.ElementType.cell.rawValue, XCUIElement.ElementType.button.rawValue,
                                  XCUIElement.ElementType.staticText.rawValue)).firstMatch
        XCTAssertTrue(result.waitForExistence(timeout: 10), "The app is not in the widget gallery")
        result.tap()
        sleep(2)
        note("widget-sizes")
        let add = springboard.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 10))
        add.tap()
        sleep(2)
        // Ends the editing: "Done", or the Home button on an iPhone that has one.
        let done = springboard.buttons["Done"].firstMatch
        if done.waitForExistence(timeout: 5) { done.tap() } else { XCUIDevice.shared.press(.home) }
        sleep(2)
    }

    @MainActor
    private func tapFirst(_ labels: [String]) throws {
        let button = springboard.buttons.matching(NSPredicate(format: "label IN %@", labels)).firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10), "No button \(labels)")
        button.tap()
    }

    /// The count is in the button's label or value ("Subhan Allah, 3").
    @MainActor
    private func count(_ ring: XCUIElement) -> Int {
        let text = ring.label + " " + ((ring.value as? String) ?? "")
        return text.split { !$0.isNumber }.compactMap { Int($0) }.first ?? -1
    }

    @MainActor
    private func waitForCount(_ expected: Int, _ ring: XCUIElement) -> TimeInterval {
        let start = Date()
        while Date().timeIntervalSince(start) < 20 {
            if count(ring) == expected { return Date().timeIntervalSince(start) }
        }
        note("stuck-at-\(count(ring))")
        XCTFail("The widget did not show \(expected) after 20 s (it shows \(count(ring)))")
        return 20
    }

    /// A picture of the Home Screen and what is on it, to see where a step stopped.
    @MainActor
    private func note(_ name: String) {
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = "home-\(name)"
        picture.lifetime = .keepAlways
        add(picture)
        let tree = XCTAttachment(string: springboard.debugDescription)
        tree.name = "home-\(name)-elements"
        tree.lifetime = .keepAlways
        add(tree)
    }
}
