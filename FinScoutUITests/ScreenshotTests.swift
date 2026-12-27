import XCTest

/// Drives the real app and keeps a picture of every main screen. Demo screens use invented data and carry a banner that says so.
@MainActor
final class ScreenshotTests: XCTestCase {
    override func setUp() async throws { continueAfterFailure = false }

    private func launch(_ arguments: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
        return app
    }
    private func shot(_ app: XCUIApplication, _ name: String) {
        let a = XCTAttachment(screenshot: app.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }
    private func tab(_ app: XCUIApplication, _ name: String) {
        let b = app.tabBars.buttons[name]
        XCTAssertTrue(b.waitForExistence(timeout: 15), "no \(name) tab")
        b.tap()
    }
    private func tap(_ e: XCUIElement, _ what: String) {
        XCTAssertTrue(e.waitForExistence(timeout: 15), "missing: \(what)")
        e.tap()
    }

    private func tour(_ app: XCUIApplication, prefix: String) {
        tab(app, "Explore"); sleep(4); shot(app, "\(prefix)-01-explore-map")
        tap(app.buttons["toggleList"], "list button"); sleep(1)
        shot(app, "\(prefix)-02-explore-list")
        tab(app, "Forecast")
        XCTAssertTrue(app.staticTexts["Hour by hour"].waitForExistence(timeout: 15))
        sleep(1); shot(app, "\(prefix)-03-forecast")
        app.swipeUp(); sleep(1); shot(app, "\(prefix)-04-forecast-hours")
        tab(app, "Scan"); sleep(1); shot(app, "\(prefix)-05-scan")
        tab(app, "Journal"); sleep(1); shot(app, "\(prefix)-06-journal")
        app.buttons["Stats"].tap(); sleep(1); shot(app, "\(prefix)-07-stats")
        tab(app, "Profile"); sleep(1); shot(app, "\(prefix)-08-profile")
    }

    func testTourLight() { tour(launch("-demo"), prefix: "light") }
    func testTourDark() { tour(launch("-demo", "-dark"), prefix: "dark") }
    func testTourLargeText() {
        tour(launch("-demo", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"), prefix: "large")
    }

    /// Photo, look-alikes, species, rule check, measurement and save.
    func testCatchFlow() {
        let app = launch("-demo")
        tab(app, "Scan")
        tap(app.buttons["demoPhoto"], "demo photo")
        XCTAssertTrue(app.staticTexts["It could be one of these"].waitForExistence(timeout: 20))
        shot(app, "flow-01-identify")
        tap(app.buttons["This is it"].firstMatch, "confirm species")
        XCTAssertTrue(app.staticTexts["verdict"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["verdict"].label, "Cannot verify")
        shot(app, "flow-02-check")
        tap(app.buttons["fact-length"], "length row")
        let field = app.textFields["lengthField"]
        tap(field, "length field")
        field.typeText("9.5")
        shot(app, "flow-03-length")
        app.navigationBars.buttons["Use"].tap()
        XCTAssertTrue(app.staticTexts["Does not meet verified requirement"].waitForExistence(timeout: 10))
        sleep(1); shot(app, "flow-04-too-short")
        tap(app.buttons["continueToSave"], "continue")
        tap(app.navigationBars.buttons["saveCatch"], "save")
        tab(app, "Journal")
        XCTAssertTrue(app.staticTexts["15 catches, only on this iPhone"].waitForExistence(timeout: 10))
    }

    func testSaveUnknownFishByHand() {
        let app = launch("-demo", "-empty")
        tab(app, "Journal")
        XCTAssertTrue(app.staticTexts["No catches yet"].waitForExistence(timeout: 10))
        shot(app, "state-journal-empty")
        tap(app.buttons["Add by hand"], "add by hand")
        tap(app.navigationBars.buttons["saveCatch"], "save")
        XCTAssertTrue(app.staticTexts["1 catch, only on this iPhone"].waitForExistence(timeout: 10))
    }

    func testOfflineForecast() {
        let app = launch("-demo", "-offline")
        tab(app, "Forecast")
        XCTAssertTrue(app.buttons["Try again"].firstMatch.waitForExistence(timeout: 20))
        shot(app, "state-forecast-offline")
    }

    func testGuideAndCoverage() {
        let app = launch("-demo", "-realSpecies")
        tab(app, "Profile")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Rule coverage'")).firstMatch.tap()
        sleep(1); shot(app, "state-coverage")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Species guide'")).firstMatch.tap()
        sleep(1); shot(app, "state-species")
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap(); search.typeText("Largemouth")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Largemouth Bass'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        sleep(1); shot(app, "state-species-detail")
        app.swipeUp(); sleep(1); shot(app, "state-species-detail-more")
    }

    /// The shipping configuration with the bundled data and no demo argument.
    func testRealAppAndLiveAccess() {
        let app = launch()
        XCTAssertTrue(app.buttons["getStarted"].waitForExistence(timeout: 20))
        shot(app, "real-01-intro")
        app.buttons["getStarted"].tap()
        // Georgia DNR's own data must not be published, so this checks that it loaded and takes no picture of it.
        let credit = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Access data: Georgia DNR'")).firstMatch
        XCTAssertTrue(credit.waitForExistence(timeout: 60), "live Georgia DNR places did not load")
        let count = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' places'")).firstMatch.label
        let number = Int(count.filter(\.isNumber)) ?? 0
        print("LIVE ACCESS: \(count)")
        XCTAssertGreaterThan(number, 200)
        tab(app, "Scan"); sleep(1); shot(app, "real-02-scan")
        tab(app, "Profile"); shot(app, "real-03-profile")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Rule coverage'")).firstMatch.tap()
        sleep(1); shot(app, "real-04-coverage")
        app.navigationBars.buttons.firstMatch.tap()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Species guide'")).firstMatch.tap()
        sleep(1); shot(app, "real-05-species")
    }
}
