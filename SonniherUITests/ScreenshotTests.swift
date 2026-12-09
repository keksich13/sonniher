import XCTest

/// Walks through the app with demo data and saves screenshots as test attachments, in English.
/// `RussianScreenshotTests` repeats every test in Russian. CI publishes the images to the `ci-screenshots` branch.
/// Elements are found by accessibility identifier or position, never by English text, so both languages work.
class ScreenshotTests: XCTestCase {
    /// The app's language for this run.
    class var language: String { "en" }
    class var region: String { "en_US" }

    override func setUp() {
        continueAfterFailure = true
    }

    func makeApp(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-SonniherDemo", "-AppleLanguages", "(\(Self.language))", "-AppleLocale", Self.region] + arguments
        return app
    }

    func testMainScreens() {
        let app = makeApp()
        app.launch()

        XCTAssertTrue(app.buttons["start-button"].waitForExistence(timeout: 20))
        checkLanguage(app)
        pause()
        snap("01-tonight")
        app.swipeUp()
        pause()
        snap("02-tonight-factors")

        tab(1, in: app)
        pause()
        snap("03-nights")

        let firstNight = app.descendants(matching: .any).matching(identifier: "night-row").firstMatch
        XCTAssertTrue(firstNight.waitForExistence(timeout: 10))
        if firstNight.exists {
            firstNight.tap()
            XCTAssertTrue(report(in: app).waitForExistence(timeout: 10))
            pause()
            snap("04-report")
            app.swipeUp()
            pause()
            snap("05-report-charts")
            app.swipeUp()
            pause()
            snap("06-report-hourly")
            app.swipeUp()
            pause()
            if let play = firstTappable(app.buttons.matching(identifier: "play-clip-talking"), in: app) {
                play.tap()
                XCTAssertTrue(app.buttons["pause-clip"].waitForExistence(timeout: 8), "Tapping play should start the clip")
                pause(1.5)
            } else {
                XCTFail("The demo night should list a sleep talk clip")
            }
            snap("07-clips")
            app.swipeUp()
            app.swipeUp()
            pause()
            snap("08-notes")
            app.navigationBars.buttons.firstMatch.tap()
        }

        tab(2, in: app)
        pause(2)
        snap("09-trends")
        app.swipeUp()
        pause()
        snap("10-trends-factors")

        tab(3, in: app)
        pause()
        snap("11-settings")
        app.swipeUp()
        pause()
        snap("12-settings-storage")
    }

    func testRecordingScreen() {
        let app = makeApp(["-SonniherDemoRecording"])
        app.launch()

        let stop = app.buttons["stop-button"]
        XCTAssertTrue(stop.waitForExistence(timeout: 20))
        pause(1.5)
        snap("13-recording")

        stop.press(forDuration: 1.6)
        XCTAssertTrue(report(in: app).waitForExistence(timeout: 10), "Morning report should open after stopping")
        pause()
        snap("14-morning-report")
    }

    func testOnboardingScreens() {
        let app = makeApp(["-SonniherShowOnboarding"])
        app.launch()

        let next = app.buttons["onboarding-next"]
        XCTAssertTrue(next.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["onboarding-skip"].exists)
        pause()
        snap("15-welcome")
        next.tap()
        pause()
        snap("16-privacy")
        next.tap()
        pause()
        snap("17-setup")
        app.buttons["onboarding-skip"].tap()
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: next)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 10), .completed, "Not now should close onboarding")
    }

    // MARK: - Helpers

    /// A few labels that prove the app really runs in the requested language.
    func checkLanguage(_ app: XCUIApplication) {
        let expected = Self.language == "ru"
            ? ["Сегодня", "Ночи", "Тренды", "Настройки"]
            : ["Tonight", "Nights", "Trends", "Settings"]
        for (index, title) in expected.enumerated() {
            XCTAssertEqual(app.tabBars.buttons.element(boundBy: index).label, title)
        }
        let start = Self.language == "ru" ? "Начать отслеживание" : "Start tracking"
        XCTAssertTrue(app.buttons["start-button"].label.contains(start), app.buttons["start-button"].label)
    }

    /// The first element of the query that is on screen, clear of the navigation and tab bars. Lazy lists keep
    /// rows just off screen in the element tree, so `firstMatch` can be a row nobody can see.
    func firstTappable(_ query: XCUIElementQuery, in app: XCUIApplication, swipes: Int = 3) -> XCUIElement? {
        for attempt in 0...swipes {
            let clear = app.frame.insetBy(dx: 0, dy: app.frame.height * 0.15)
            let visible = query.allElementsBoundByIndex.first { candidate in
                candidate.exists && candidate.isHittable
                    && clear.contains(CGPoint(x: candidate.frame.midX, y: candidate.frame.midY))
            }
            if let visible { return visible }
            if attempt < swipes { app.swipeUp() }
        }
        return nil
    }

    func tab(_ index: Int, in app: XCUIApplication) {
        app.tabBars.buttons.element(boundBy: index).tap()
    }

    func report(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "night-report").firstMatch
    }

    func pause(_ seconds: TimeInterval = 1) {
        Thread.sleep(forTimeInterval: seconds)
    }

    func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = "\(Self.language)-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}

/// Every screenshot test again, with the app in Russian.
final class RussianScreenshotTests: ScreenshotTests {
    override class var language: String { "ru" }
    override class var region: String { "ru_RU" }
}
