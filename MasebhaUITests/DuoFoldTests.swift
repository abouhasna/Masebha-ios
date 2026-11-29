import XCTest

/// iPhone Duo only: counting continues when the phone is unfolded or folded in the middle of a count
/// (same dhikr, same numbers), and the counter's ▶ ☾ − ⋮ buttons stay reachable on both screens.
/// Runs only in CI's Duo job, where scripts/ci/duo-screenshots.sh starts the fold bridge and passes
/// its port; skipped everywhere else (normal iPhones included).
final class DuoFoldTests: XCTestCase {
    private var port = ""

    override func setUpWithError() throws {
        continueAfterFailure = false
        let given = ProcessInfo.processInfo.environment["DUO_HINGE_PORT"]
        try XCTSkipIf(given == nil, "Only in the iPhone Duo fold run")
        port = given ?? ""
    }

    @MainActor
    func testCountingContinuesWhenUnfoldingAndFolding() throws {
        setHinge("closed")
        let app = launchApp(LaunchOptions(language: "ar", demoData: true))
        app.openCard("الله أكبر")
        app.count(5)
        XCTAssertEqual(app.value("counter.current"), "5")
        let total = app.value("counter.total")
        attachScreen(largest: false, "F1-folded-counting")
        var unreachable = unreachableButtons(app, "folded")

        setHinge("flat")
        XCTAssertTrue(app.element("counter.current").waitForExistence(timeout: 10), "The counter closed when unfolding")
        XCTAssertEqual(app.value("counter.current"), "5", "The count changed when unfolding")
        XCTAssertEqual(app.value("counter.total"), total)
        app.count(2)
        XCTAssertEqual(app.value("counter.current"), "7")
        attachScreen(largest: true, "F2-unfolded-same-dhikr")
        unreachable += unreachableButtons(app, "unfolded")

        setHinge("closed")
        XCTAssertTrue(app.element("counter.current").waitForExistence(timeout: 10), "The counter closed when folding")
        XCTAssertEqual(app.value("counter.current"), "7", "The count changed when folding")
        attachScreen(largest: false, "F3-folded-again")
        unreachable += unreachableButtons(app, "folded again")

        // The menu opens from the bar on the folded screen (what iOS shows is photographed).
        let more = app.buttons["counter.more"].firstMatch
        if more.exists && more.isHittable {
            more.tap()
            sleep(1)
            attachScreen(largest: false, "F4-folded-again-menu")
        }
        XCTAssertTrue(unreachable.isEmpty, "Counter buttons not reachable: \(unreachable.joined(separator: ", "))")
    }

    /// The counter's bar buttons that cannot be tapped right now ("timer (unfolded)", …). Also saves
    /// the screen's element tree (positions included), to see where iOS put the bar.
    @MainActor
    private func unreachableButtons(_ app: XCUIApplication, _ state: String) -> [String] {
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = "Elements (\(state))"
        tree.lifetime = .keepAlways
        add(tree)
        // A button partly off the screen makes isHittable fail the whole test, so the frame is checked
        // first: the button must lie entirely on the screen.
        let screen = app.windows.firstMatch.frame
        return ["counter.timer", "counter.power", "counter.undo", "counter.more"].compactMap { id in
            let button = app.buttons[id].firstMatch
            let reachable = button.exists && !button.frame.isEmpty && screen.contains(button.frame) && button.isHittable
            return reachable ? nil : "\(id) (\(state))"
        }
    }

    /// Folds or unfolds the simulator through CI's bridge (scripts/ci/duo-hinge-server.py).
    private func setHinge(_ state: String, file: StaticString = #filePath, line: UInt = #line) {
        let udid = ProcessInfo.processInfo.environment["SIMULATOR_UDID"] ?? "booted"
        let reply = URL(string: "http://127.0.0.1:\(port)/hinge?state=\(state)&udid=\(udid)")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        XCTAssertTrue(reply.contains("hinge set to"), "Fold bridge: \(reply)", file: file, line: line)
        sleep(3)   // the switch between the two screens is animated
    }

    /// The Duo's two screens: the outer one (smaller) when folded, the inner one (larger) when unfolded.
    @MainActor
    private func attachScreen(largest: Bool, _ name: String) {
        func pixels(_ shot: XCUIScreenshot) -> CGFloat {
            shot.image.size.width * shot.image.size.height * shot.image.scale * shot.image.scale
        }
        let shots = XCUIScreen.screens.map { $0.screenshot() }.sorted { pixels($0) < pixels($1) }
        guard let shot = largest ? shots.last : shots.first else { return }
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
