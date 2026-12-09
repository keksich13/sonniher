import XCTest

/// Walks through the app with demo data and saves screenshots as test attachments.
/// CI exports them as the `screenshots` artifact.
final class ScreenshotTests: XCTestCase {
    override func setUp() {
        continueAfterFailure = true
    }

    func testMainScreens() {
        let app = XCUIApplication()
        app.launchArguments = ["-SonniherDemo"]
        app.launch()

        XCTAssertTrue(app.tabBars.buttons["Tonight"].waitForExistence(timeout: 20))
        pause()
        snap("01-tonight")
        app.swipeUp()
        pause()
        snap("02-tonight-factors")

        app.tabBars.buttons["Nights"].tap()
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
            let play = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Play Sleep talk'")).firstMatch
            if play.waitForExistence(timeout: 5) {
                play.tap()
                XCTAssertTrue(app.buttons["Pause"].waitForExistence(timeout: 5), "Tapping play should start the clip")
                pause(1.5)
            }
            snap("07-clips")
            app.swipeUp()
            app.swipeUp()
            pause()
            snap("08-notes")
            app.navigationBars.buttons.firstMatch.tap()
        }

        app.tabBars.buttons["Trends"].tap()
        pause(2)
        snap("09-trends")
        app.swipeUp()
        pause()
        snap("10-trends-factors")

        app.tabBars.buttons["Settings"].tap()
        pause()
        snap("11-settings")
    }

    func testRecordingScreen() {
        let app = XCUIApplication()
        app.launchArguments = ["-SonniherDemo", "-SonniherDemoRecording"]
        app.launch()

        let stop = app.buttons["Stop tracking"]
        XCTAssertTrue(stop.waitForExistence(timeout: 20))
        pause(1.5)
        snap("12-recording")

        stop.press(forDuration: 1.6)
        XCTAssertTrue(report(in: app).waitForExistence(timeout: 10), "Morning report should open after stopping")
        pause()
        snap("13-morning-report")
    }

    private func report(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: "night-report").firstMatch
    }

    private func pause(_ seconds: TimeInterval = 1) {
        Thread.sleep(forTimeInterval: seconds)
    }

    private func snap(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
