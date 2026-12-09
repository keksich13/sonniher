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

        // Favorites only. The demo night starts with one favorite sound.
        chooseFilter("Favorites only", in: app)
        let favorites = soundCount(in: app, header: "All sounds")
        XCTAssertGreaterThan(favorites, 0, "The demo night has a favorite sound")
        XCTAssertLessThan(favorites, total, "Favorites only should hide the other sounds")
        chooseFilter("Favorites only", in: app)
        XCTAssertEqual(soundCount(in: app, header: "All sounds"), total)

        // Starring a sound adds it to the favorites; unstarring removes it.
        firstActionsMenu(in: app).tap()
        guard let star = menuItem(["Add to favorites", "Remove from favorites"], in: app) else {
            return failWithHierarchy("The sound's menu should offer favorites", app)
        }
        let expected = star.label == "Add to favorites" ? favorites + 1 : favorites - 1
        star.tap()
        waitForMenuToClose(star)
        chooseFilter("Favorites only", in: app)
        XCTAssertEqual(soundCount(in: app, header: "All sounds"), expected)
        chooseFilter("Favorites only", in: app)
        XCTAssertEqual(soundCount(in: app, header: "All sounds"), total)

        // Relabel a sound: it keeps its place and shows that it was changed.
        for target in ["Breathing", "Snoring"] {
            firstActionsMenu(in: app).tap()
            guard let change = menuItem(["Change label"], in: app) else {
                return failWithHierarchy("The sound's menu should offer Change label", app)
            }
            change.tap()
            guard let label = menuItem([target], in: app) else {
                return failWithHierarchy("Change label should list \(target)", app)
            }
            label.tap()
            waitForMenuToClose(label)
            if app.images["Relabeled"].firstMatch.waitForExistence(timeout: 3) { break }
        }
        XCTAssertTrue(app.images["Relabeled"].firstMatch.exists, "A relabeled sound should be marked")
        XCTAssertEqual(soundCount(in: app, header: "All sounds"), total)

        // Delete a sound after confirming.
        firstActionsMenu(in: app).tap()
        guard let delete = menuItem(["Delete"], in: app) else {
            return failWithHierarchy("The sound's menu should offer Delete", app)
        }
        delete.tap()
        XCTAssertTrue(app.staticTexts["Delete this sound?"].waitForExistence(timeout: 5))
        guard let confirm = menuItem(["Delete"], in: app) else {
            return failWithHierarchy("Deleting should ask to confirm", app)
        }
        confirm.tap()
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

    /// Opens the filter menu above the list of sounds and picks an item in it.
    private func chooseFilter(_ title: String, in app: XCUIApplication) {
        let filter = app.buttons["Filter sounds"]
        scrollTo(filter, in: app, above: true)
        // A long menu opens downwards and scrolls; near the top of the screen all of it shows.
        bringNearTop(filter, in: app)
        filter.tap()
        var item = menuItem([title], in: app, timeout: 4)
        if item == nil {
            // The first tap can land while another menu is still closing.
            filter.tap()
            item = menuItem([title], in: app)
        }
        guard let item else { return failWithHierarchy("The filter menu should list \(title)", app) }
        item.tap()
        Thread.sleep(forTimeInterval: 0.8)
        if item.exists && item.isHittable {
            // Some menus stay open after a toggle; tap outside to close.
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap()
        }
        waitForMenuToClose(item)
    }

    /// The first of the titles that shows up in an open menu or dialog. Menus show items as buttons, switches
    /// or cells; plain text is only tried at the end, because rows on screen can carry the same words.
    private func menuItem(_ titles: [String], in app: XCUIApplication, timeout: TimeInterval = 5) -> XCUIElement? {
        func find(_ types: [XCUIElement.ElementType]) -> XCUIElement? {
            for title in titles {
                let matches = app.descendants(matching: .any)
                    .matching(NSPredicate(format: "identifier == %@ OR label == %@", title, title))
                for type in types {
                    let element = matches.matching(type, identifier: nil).firstMatch
                    if element.exists && element.isHittable { return element }
                }
            }
            return nil
        }
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            if let item = find([.button, .switch, .cell, .menuItem]) { return item }
            Thread.sleep(forTimeInterval: 0.25)
        } while Date() < deadline
        return find([.staticText, .other])
    }

    private func waitForMenuToClose(_ item: XCUIElement) {
        let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false OR hittable == false"), object: item)
        _ = XCTWaiter().wait(for: [closed], timeout: 5)
        Thread.sleep(forTimeInterval: 0.5)
    }

    /// Drags the screen so the element sits in the top quarter.
    private func bringNearTop(_ element: XCUIElement, in app: XCUIApplication) {
        guard element.exists else { return }
        let distance = element.frame.midY - app.frame.height * 0.22
        guard abs(distance) > 40 else { return }
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: distance > 0 ? 0.8 : 0.3))
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -distance)),
                    withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    /// Fails the test with the screen's element tree attached, to see what was there instead.
    private func failWithHierarchy(_ message: String, _ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let attachment = XCTAttachment(string: app.debugDescription)
        attachment.name = "hierarchy"
        attachment.lifetime = .keepAlways
        add(attachment)
        XCTFail(message, file: file, line: line)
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
