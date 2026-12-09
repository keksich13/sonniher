import XCTest

/// End-to-end checks of what people do in the app, run in English with the demo nights.
/// Each launch starts from fresh demo data and default settings (see `DemoData.prepareDefaults`).
final class FlowTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    // MARK: - Onboarding and recording

    func testOnboardingAsksForTheMicrophone() {
        let app = launch(["-SonniherShowOnboarding"])
        let next = app.buttons["onboarding-next"]
        XCTAssertTrue(next.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Welcome to Sonniher"].exists)
        next.tap()
        next.tap()
        waitFor(next, "label == 'Allow microphone'")
        next.tap()
        allowMicrophoneIfAsked()
        waitFor(next, "exists == false")
        XCTAssertTrue(app.buttons["start-button"].isHittable, "Onboarding should close and show Tonight")
    }

    func testShowWelcomeTipsAgainFromSettings() {
        let app = launch()
        tab(3, in: app)
        let again = app.buttons["show-onboarding"]
        scrollTo(again, in: app)
        again.tap()
        XCTAssertTrue(app.buttons["onboarding-next"].waitForExistence(timeout: 10))
        app.buttons["onboarding-skip"].tap()
        waitFor(app.buttons["onboarding-next"], "exists == false")
    }

    func testStartListeningThenStopForTheMorningReport() throws {
        let app = launch()
        let start = app.buttons["start-button"]
        XCTAssertTrue(start.waitForExistence(timeout: 20))
        start.tap()
        allowMicrophoneIfAsked()

        let stop = app.buttons["stop-button"]
        let failed = app.alerts["Couldn't start"]
        let denied = app.alerts["Microphone access needed"]
        let shown = waitForAny([stop, failed, denied], timeout: 20)
        if shown == failed {
            let message = failed.staticTexts.allElementsBoundByIndex.map(\.label).joined(separator: " ")
            failed.buttons.firstMatch.tap()
            throw XCTSkip("This simulator has no microphone input. The app showed: \(message)")
        }
        XCTAssertNotEqual(shown, denied, "Microphone permission was denied")
        XCTAssertEqual(shown, stop, "The listening screen should open")

        Thread.sleep(forTimeInterval: 5)
        XCTAssertTrue(app.buttons["stop-button"].isHittable)
        stop.press(forDuration: 1.6)

        let report = app.descendants(matching: .any).matching(identifier: "night-report").firstMatch
        XCTAssertTrue(report.waitForExistence(timeout: 15), "The morning report should open after stopping")
        app.buttons["Done"].tap()
        waitFor(report, "exists == false")

        tab(1, in: app)
        let newest = app.descendants(matching: .any).matching(identifier: "night-row").firstMatch
        XCTAssertTrue(newest.waitForExistence(timeout: 5))
        XCTAssertFalse(newest.label.contains("Recording"), "The stopped night should be finished: \(newest.label)")
    }

    // MARK: - Morning report

    func testFilterFavoriteRelabelAndDeleteSounds() {
        let app = launch()
        openLatestNight(in: app)

        let total = soundCount(in: app, header: "All sounds")
        XCTAssertGreaterThan(total, 2)

        // Filtering by a tile shows only that sound.
        scrollTo(app.buttons["tile-talking"], in: app, above: true)
        let talkTile = app.buttons["tile-talking"]
        let talking = Int(talkTile.label.components(separatedBy: ": ").last?.components(separatedBy: ",").first ?? "") ?? -1
        talkTile.tap()
        XCTAssertEqual(soundCount(in: app, header: "Sleep talk"), talking)
        let otherPlayButtons = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'play-clip-' AND identifier != 'play-clip-talking'"))
        XCTAssertEqual(otherPlayButtons.count, 0, "Only sleep talk should be listed")
        scrollTo(app.buttons["tile-talking"], in: app, above: true)
        app.buttons["tile-talking"].tap()
        XCTAssertEqual(soundCount(in: app, header: "All sounds"), total)

        // Favorite the first sound, then show favorites only.
        firstActionsMenu(in: app).tap()
        app.buttons["Add to favorites"].tap()
        XCTAssertTrue(app.images["Favorite"].firstMatch.waitForExistence(timeout: 5))
        app.buttons["Filter sounds"].tap()
        tapMenuItem("Favorites only", in: app)
        XCTAssertEqual(soundCount(in: app, header: "All sounds"), 1)
        app.buttons["Filter sounds"].tap()
        tapMenuItem("Favorites only", in: app)
        XCTAssertEqual(soundCount(in: app, header: "All sounds"), total)

        // Relabel a sound: it keeps its place and shows that it was changed.
        for target in ["Breathing", "Snoring"] {
            firstActionsMenu(in: app).tap()
            app.buttons["Change label"].tap()
            app.buttons[target].firstMatch.tap()
            if app.images["Relabeled"].firstMatch.waitForExistence(timeout: 3) { break }
        }
        XCTAssertTrue(app.images["Relabeled"].firstMatch.exists, "A relabeled sound should be marked")
        XCTAssertEqual(soundCount(in: app, header: "All sounds"), total)

        // Delete a sound after confirming.
        firstActionsMenu(in: app).tap()
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Delete this sound?"].waitForExistence(timeout: 5))
        app.buttons["Delete"].firstMatch.tap()
        XCTAssertEqual(soundCount(in: app, header: "All sounds"), total - 1)
    }

    func testPlayAllQueuesEveryClip() {
        let app = launch()
        openLatestNight(in: app)
        let playAll = app.buttons["play-all"]
        scrollTo(playAll, in: app)
        playAll.tap()
        XCTAssertTrue(app.buttons["pause-clip"].waitForExistence(timeout: 5), "The first clip should play")
        let next = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Next ('")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 5), "A skip button should show the clips left")
        let before = next.label
        next.tap()
        waitFor(next, "label != '\(before)'")
        XCTAssertTrue(app.buttons["pause-clip"].waitForExistence(timeout: 5), "The next clip should play")
    }

    func testNotesAndWakeFeelingAreSaved() {
        let app = launch()
        openLatestNight(in: app)

        let rating = app.buttons["rating-2"]
        scrollTo(rating, in: app)
        rating.tap()
        waitFor(rating, "selected == true")

        let caffeine = app.buttons["factor-caffeine"]
        scrollTo(caffeine, in: app)
        XCTAssertFalse(caffeine.isSelected)
        caffeine.tap()
        waitFor(caffeine, "selected == true")

        let note = app.descendants(matching: .any).matching(identifier: "night-note").firstMatch
        scrollTo(note, in: app)
        note.tap()
        note.typeText(" Slept on my side.")
        app.swipeDown()
        Thread.sleep(forTimeInterval: 1.5) // notes are saved after a short pause in typing

        app.navigationBars.buttons.firstMatch.tap()
        openLatestNight(in: app, fromNightsTab: false)
        let savedNote = app.descendants(matching: .any).matching(identifier: "night-note").firstMatch
        scrollTo(savedNote, in: app)
        XCTAssertTrue((savedNote.value as? String ?? "").contains("Slept on my side."), "\(String(describing: savedNote.value))")
        XCTAssertTrue(app.buttons["rating-2"].isSelected)
        scrollTo(app.buttons["factor-caffeine"], in: app)
        XCTAssertTrue(app.buttons["factor-caffeine"].isSelected)
    }

    // MARK: - Nights, trends, settings

    func testSwipeToDeleteANight() {
        let app = launch()
        tab(1, in: app)
        let first = app.descendants(matching: .any).matching(identifier: "night-row").firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        let deleted = first.label
        first.swipeLeft()
        let delete = app.buttons["Delete"].firstMatch
        if delete.waitForExistence(timeout: 3) { delete.tap() }
        waitFor(app.descendants(matching: .any).matching(identifier: "night-row").firstMatch, "label != %@", deleted)
    }

    func testExportOpensTheShareSheet() {
        let app = launch()
        tab(1, in: app)
        let export = app.buttons["export-all"]
        XCTAssertTrue(export.waitForExistence(timeout: 10))
        export.tap()
        let sheet = app.otherElements["ActivityListView"]
        let title = app.staticTexts["Sonniher events"]
        XCTAssertNotNil(waitForAny([sheet, title], timeout: 10), "The share sheet should open with the CSV")
    }

    func testTrendsRangesAndFactors() {
        let app = launch()
        tab(2, in: app)
        XCTAssertTrue(app.staticTexts["Average night"].waitForExistence(timeout: 10))
        let range = app.segmentedControls.firstMatch
        range.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.staticTexts["7"].waitForExistence(timeout: 5), "7 nights in the weekly view")
        range.buttons.element(boundBy: 2).tap()
        XCTAssertTrue(app.staticTexts["14"].waitForExistence(timeout: 5), "All 14 demo nights")
        let alcohol = app.staticTexts["Alcohol"]
        scrollTo(alcohol, in: app)
        XCTAssertTrue(alcohol.exists, "Demo nights tagged with alcohol should be compared")
    }

    func testSettingsAreKeptBetweenLaunches() {
        var app = launch()
        tab(3, in: app)
        let sensitivity = app.segmentedControls["sensitivity-picker"]
        XCTAssertTrue(sensitivity.waitForExistence(timeout: 10))
        XCTAssertTrue(sensitivity.buttons.element(boundBy: 1).isSelected, "Medium is the default")
        sensitivity.buttons.element(boundBy: 2).tap()
        XCTAssertTrue(sensitivity.buttons.element(boundBy: 2).isSelected)
        let keepScreenOn = app.switches["keep-screen-on"]
        scrollTo(keepScreenOn, in: app)
        XCTAssertEqual(keepScreenOn.value as? String, "0")
        toggle(keepScreenOn)
        waitFor(keepScreenOn, "value == '1'")

        app.terminate()
        app = launch(["-SonniherKeepSettings"])
        tab(3, in: app)
        XCTAssertTrue(app.segmentedControls["sensitivity-picker"].buttons.element(boundBy: 2).waitForExistence(timeout: 10))
        XCTAssertTrue(app.segmentedControls["sensitivity-picker"].buttons.element(boundBy: 2).isSelected, "High is kept")
        scrollTo(app.switches["keep-screen-on"], in: app)
        XCTAssertEqual(app.switches["keep-screen-on"].value as? String, "1")
    }

    func testDeleteEverything() {
        let app = launch()
        tab(3, in: app)
        let deleteAll = app.buttons["delete-all"]
        scrollTo(deleteAll, in: app)
        deleteAll.tap()
        let confirm = app.buttons["Delete everything"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        tab(1, in: app)
        XCTAssertTrue(app.staticTexts["No nights yet"].waitForExistence(timeout: 5))
        tab(2, in: app)
        XCTAssertTrue(app.staticTexts["No trends yet"].waitForExistence(timeout: 5))
        tab(0, in: app)
        XCTAssertTrue(app.buttons["start-button"].exists)
    }

    // MARK: - Helpers

    private func launch(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-SonniherDemo", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"] + arguments
        app.launch()
        return app
    }

    private func tab(_ index: Int, in app: XCUIApplication) {
        let button = app.tabBars.buttons.element(boundBy: index)
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        button.tap()
    }

    private func openLatestNight(in app: XCUIApplication, fromNightsTab: Bool = true) {
        if fromNightsTab { tab(1, in: app) }
        let row = app.descendants(matching: .any).matching(identifier: "night-row").firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "night-report").firstMatch.waitForExistence(timeout: 10))
    }

    /// Reads "All sounds (12)" or "Sleep talk (3)" above the list of sounds.
    private func soundCount(in app: XCUIApplication, header: String) -> Int {
        let title = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", header + " (")).firstMatch
        scrollTo(title, in: app)
        XCTAssertTrue(title.exists, "No list header starting with \(header)")
        let number = title.label.dropFirst(header.count + 2).dropLast()
        return Int(number) ?? -1
    }

    /// The "…" button of the first sound on screen.
    private func firstActionsMenu(in app: XCUIApplication) -> XCUIElement {
        let buttons = app.buttons.matching(identifier: "event-actions")
        for _ in 0..<12 {
            if let visible = buttons.allElementsBoundByIndex.first(where: { $0.exists && $0.isHittable }) { return visible }
            app.swipeUp()
        }
        XCTFail("No sound on screen to act on")
        return buttons.firstMatch
    }

    private func tapMenuItem(_ title: String, in app: XCUIApplication) {
        let button = app.buttons[title].firstMatch
        let toggle = app.switches[title].firstMatch
        let item = waitForAny([button, toggle], timeout: 5) ?? button
        item.tap()
        Thread.sleep(forTimeInterval: 0.6)
        if button.exists && button.isHittable {
            // Some menus stay open after a toggle; tap outside to close.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        }
    }

    /// Swipes the screen until the element is on it. Lazy lists unload what's off screen, so an element
    /// that doesn't exist yet is looked for further down, unless `above` says it's above.
    private func scrollTo(_ element: XCUIElement, in app: XCUIApplication, above: Bool = false) {
        for _ in 0..<12 {
            if element.exists && element.isHittable { return }
            let isAbove = element.exists ? element.frame.midY < app.frame.midY : above
            if isAbove {
                app.swipeDown()
            } else {
                app.swipeUp()
            }
        }
        XCTAssertTrue(element.exists && element.isHittable, "Could not scroll to \(element)")
    }

    private func toggle(_ element: XCUIElement) {
        let inner = element.switches.firstMatch
        if inner.exists {
            inner.tap()
        } else {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        }
    }

    private func allowMicrophoneIfAsked() {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let alert = springboard.alerts.firstMatch
        guard alert.waitForExistence(timeout: 5) else { return }
        for title in ["Allow", "OK"] where alert.buttons[title].exists {
            alert.buttons[title].tap()
            return
        }
        alert.buttons.element(boundBy: alert.buttons.count - 1).tap()
    }

    private func waitFor(_ element: XCUIElement, _ format: String, _ arguments: Any...) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: format, argumentArray: arguments), object: element)
        XCTAssertEqual(XCTWaiter().wait(for: [expectation], timeout: 10), .completed, "Timed out waiting for \(format) on \(element)")
    }

    /// The first of the elements to appear, or nil.
    private func waitForAny(_ elements: [XCUIElement], timeout: TimeInterval) -> XCUIElement? {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if let found = elements.first(where: \.exists) { return found }
            Thread.sleep(forTimeInterval: 0.25)
        } while Date() < deadline
        return nil
    }
}
