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
        let b = app.buttons["tab-\(name)"]
        XCTAssertTrue(b.waitForExistence(timeout: 15), "no \(name) tab")
        b.tap()
    }
    private func tap(_ e: XCUIElement, _ what: String) {
        XCTAssertTrue(e.waitForExistence(timeout: 15), "missing: \(what)")
        e.tap()
    }

    /// On a slow machine a tap can land while the sheet is still opening, and typing before the field has focus fails the test.
    private func hasFocus(_ e: XCUIElement) -> Bool {
        let focused = XCTNSPredicateExpectation(predicate: NSPredicate(format: "hasKeyboardFocus == true"), object: e)
        return XCTWaiter().wait(for: [focused], timeout: 10) == .completed
    }

    private func tour(_ app: XCUIApplication, prefix: String) {
        tab(app, "Explore"); sleep(5); shot(app, "\(prefix)-01-explore-map")
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Demo Pier Park'")).firstMatch, "a place")
        XCTAssertTrue(app.buttons["placeCard"].waitForExistence(timeout: 10))
        sleep(4); shot(app, "\(prefix)-02-explore-place")
        tap(app.buttons["toggleList"], "list button"); sleep(1); shot(app, "\(prefix)-03-explore-list")
        tab(app, "Forecast")
        XCTAssertTrue(app.staticTexts["Hour by hour"].waitForExistence(timeout: 15))
        sleep(1); shot(app, "\(prefix)-04-forecast")
        app.swipeUp(); sleep(1); shot(app, "\(prefix)-05-forecast-hours")
        tab(app, "Scan"); sleep(1); shot(app, "\(prefix)-06-scan")
        tap(app.buttons["closeScan"], "close the camera")
        tab(app, "Journal"); sleep(2); shot(app, "\(prefix)-07-journal")
        tap(app.buttons["segment-Stats"], "stats"); sleep(1); shot(app, "\(prefix)-08-stats")
        tab(app, "Profile"); sleep(1); shot(app, "\(prefix)-09-profile-trip")
        app.swipeUp(); sleep(1); shot(app, "\(prefix)-10-profile-records")
        app.swipeDown(); app.swipeDown()
        tap(app.buttons["segment-Profile"], "profile"); sleep(1); shot(app, "\(prefix)-11-profile-settings")
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Species guide'")).firstMatch, "guide")
        sleep(2); shot(app, "\(prefix)-12-species-guide")
    }

    func testTourLight() { tour(launch("-demo"), prefix: "light") }
    func testTourDark() { tour(launch("-demo", "-dark"), prefix: "dark") }
    func testTourLargeText() {
        tour(launch("-demo", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"), prefix: "large")
    }

    /// Photo, look-alikes, species, rule check, measurement and save.
    func testCatchFlow() { catchFlow(launch("-demo"), prefix: "flow-light") }
    func testCatchFlowDark() { catchFlow(launch("-demo", "-dark"), prefix: "flow-dark") }

    private func catchFlow(_ app: XCUIApplication, prefix: String) {
        tab(app, "Scan")
        tap(app.buttons["shutter"], "shutter")
        XCTAssertTrue(app.staticTexts["It could be one of these"].waitForExistence(timeout: 20))
        sleep(1); shot(app, "\(prefix)-01-identify")
        tap(app.buttons["This is it"].firstMatch, "confirm species")
        XCTAssertTrue(app.buttons["checkRules"].waitForExistence(timeout: 10))
        sleep(1); shot(app, "\(prefix)-02-result")
        tap(app.buttons["checkRules"], "check the rules")
        XCTAssertTrue(app.staticTexts["verdict"].waitForExistence(timeout: 10))
        XCTAssertEqual(app.staticTexts["verdict"].label, "Cannot verify")
        sleep(1); shot(app, "\(prefix)-03-check")
        tap(app.buttons["fact-length"], "length row")
        let field = app.textFields["lengthField"]
        tap(field, "length field")
        if !hasFocus(field) { field.tap() }
        XCTAssertTrue(hasFocus(field), "the length field did not take the keyboard")
        field.typeText("9.5")
        shot(app, "\(prefix)-04-length")
        app.navigationBars.buttons["Use"].tap()
        XCTAssertTrue(app.staticTexts["Does not meet verified requirement"].waitForExistence(timeout: 10))
        sleep(1); shot(app, "\(prefix)-05-too-short")
        tap(app.buttons["continueToSave"], "continue")
        tap(app.navigationBars.buttons["saveCatch"], "save")
        tap(app.buttons["closeScan"], "close the camera")
        tab(app, "Journal")
        XCTAssertTrue(app.staticTexts["15 Catches"].waitForExistence(timeout: 10))
    }

    func testSaveUnknownFishByHand() {
        let app = launch("-demo", "-empty")
        tab(app, "Journal")
        XCTAssertTrue(app.staticTexts["No catches yet"].waitForExistence(timeout: 10))
        shot(app, "state-journal-empty")
        tap(app.buttons["Add by hand"], "add by hand")
        tap(app.navigationBars.buttons["saveCatch"], "save")
        XCTAssertTrue(app.staticTexts["1 Catch"].waitForExistence(timeout: 10))
    }

    func testOfflineForecast() {
        let app = launch("-demo", "-offline")
        tab(app, "Forecast")
        XCTAssertTrue(app.buttons["Try again"].firstMatch.waitForExistence(timeout: 20))
        shot(app, "state-forecast-offline")
    }

    /// Loading, saved copies after the connection is lost, and a refused camera.
    func testOtherStates() {
        let slow = launch("-demo", "-slow")
        tab(slow, "Forecast")
        XCTAssertTrue(slow.staticTexts["Loading conditions"].waitForExistence(timeout: 10))
        shot(slow, "state-forecast-loading")
        slow.terminate()

        let stale = launch("-demo", "-offlineAfterFirst")
        tab(stale, "Forecast")
        XCTAssertTrue(stale.staticTexts["Latest reading"].waitForExistence(timeout: 20))
        let top = stale.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        top.press(forDuration: 0.1, thenDragTo: stale.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.85)))
        sleep(4); shot(stale, "state-forecast-after-refresh")
        XCTAssertTrue(stale.staticTexts["Last saved reading"].waitForExistence(timeout: 20), "saved copies are not marked")
        sleep(1); shot(stale, "state-forecast-saved-copy")
        stale.terminate()

        let denied = launch("-demo", "-cameraDenied")
        tab(denied, "Scan")
        XCTAssertTrue(denied.buttons["Open Settings"].waitForExistence(timeout: 10))
        shot(denied, "state-camera-denied")
    }

    /// Closed, restricted and unconfirmed places stay hidden until asked for, and are labeled when shown.
    func testPlaceStatuses() {
        let app = launch("-demo")
        XCTAssertTrue(app.staticTexts["3 places"].waitForExistence(timeout: 15))
        tap(app.buttons["filters"], "filters")
        let toggle = app.switches["Include places not verified"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        toggle.switches.firstMatch.tap()
        tap(app.navigationBars.buttons["Done"], "done")
        XCTAssertTrue(app.staticTexts["5 places"].waitForExistence(timeout: 10))
        sleep(3); shot(app, "state-places-all")
        tap(app.buttons["searchPlaces"], "search")
        let search = app.textFields["searchField"]
        tap(search, "search field"); search.typeText("Pier Park\n")
        XCTAssertTrue(app.staticTexts["1 place"].waitForExistence(timeout: 10))
        sleep(3); shot(app, "state-places-search")
        tap(app.buttons["searchPlaces"], "close search")
        XCTAssertTrue(app.staticTexts["5 places"].waitForExistence(timeout: 10))
        tap(app.buttons["toggleList"], "list button")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Demo Closed Ramp' AND label CONTAINS 'Closed'")).firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Demo Old Landing' AND label CONTAINS 'Access not verified'")).firstMatch.exists)
        sleep(1); shot(app, "state-places-list")
    }

    /// Kept counts, the journal count and undo follow an edit and a deletion.
    func testEditAndDelete() {
        let app = launch("-demo")
        tab(app, "Profile")
        XCTAssertTrue(app.staticTexts["Trip Bag Log (3 kept)"].waitForExistence(timeout: 10))
        tab(app, "Journal")
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Largemouth Bass, 18.5 in'")).firstMatch, "first catch")
        sleep(1); shot(app, "state-catch-detail")
        tap(app.navigationBars.buttons["Edit"], "edit")
        tap(app.segmentedControls["disposition"].buttons["Released"], "released")
        shot(app, "state-catch-form")
        tap(app.navigationBars.buttons["saveCatch"], "save")
        tab(app, "Profile")
        XCTAssertTrue(app.staticTexts["Trip Bag Log (2 kept)"].waitForExistence(timeout: 10), "the bag did not follow the edit")
        tab(app, "Journal")
        tap(app.navigationBars.buttons["Delete catch"], "delete")
        tap(app.buttons["Delete"].firstMatch, "confirm delete")
        XCTAssertTrue(app.staticTexts["13 Catches"].waitForExistence(timeout: 10), "the count did not follow the deletion")
        tap(app.buttons["Undo"], "undo")
        XCTAssertTrue(app.staticTexts["14 Catches"].waitForExistence(timeout: 10), "undo did not bring the catch back")
    }

    func testGuideAndCoverage() {
        let app = launch("-demo")
        tab(app, "Profile")
        tap(app.buttons["segment-Profile"], "profile")
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Rule coverage'")).firstMatch, "rule coverage")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Invented for the demo'")).firstMatch.waitForExistence(timeout: 10), "demo rules could pass for reviewed ones")
        sleep(1); shot(app, "state-coverage")
        app.navigationBars.buttons.firstMatch.tap()
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Species guide'")).firstMatch, "species guide")
        sleep(1); shot(app, "state-species")
        let search = app.textFields["speciesSearch"]
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap(); search.typeText("Largemouth")
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Largemouth Bass'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.tap()
        sleep(1); shot(app, "state-species-detail")
        app.swipeUp(); sleep(1); shot(app, "state-species-detail-more")
        let compare = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Compare side by side'")).firstMatch
        tap(compare, "compare")
        XCTAssertTrue(app.staticTexts["How to tell them apart"].waitForExistence(timeout: 10))
        sleep(1); shot(app, "state-species-compare")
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
        let began = Date()
        func step(_ s: String) { print("REAL STEP: \(s) at \(Int(Date().timeIntervalSince(began))) s") }
        // The bundled coastal list stands beside the live places.
        tap(app.buttons["searchPlaces"], "search")
        let search = app.textFields["searchField"]
        tap(search, "search field"); search.typeText("Harris Neck Creek Fishing Dock\n")
        XCTAssertTrue(app.staticTexts["1 place"].waitForExistence(timeout: 10), "the coastal list is missing")
        step("coast found")
        app.buttons["Clear search"].tap()
        step("search cleared")
        tap(search, "search field"); search.typeText("Tybee Ocean Pier\n")
        step("second search")
        tap(app.buttons["showUnverified"], "show places without verified access")
        XCTAssertTrue(app.staticTexts["1 place"].waitForExistence(timeout: 10), "a search hides that a place is unverified")
        step("unverified shown")
        tab(app, "Scan"); sleep(1); shot(app, "real-02-scan")
        step("scan open")
        tap(app.buttons["closeScan"], "close the camera")
        tab(app, "Profile")
        tap(app.buttons["segment-Profile"], "profile"); shot(app, "real-03-profile")
        _ = app.buttons["segment-Profile"].waitForExistence(timeout: 5)
        print("REAL PROFILE: state=\(app.state.rawValue) selected=\(app.buttons["segment-Profile"].isSelected) trip=\(app.buttons["Start a trip"].exists) buttons=\(app.buttons.count)")
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Rule coverage'")).firstMatch, "rule coverage")
        sleep(1); shot(app, "real-04-coverage")
        app.navigationBars.buttons.firstMatch.tap()
        tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Species guide'")).firstMatch, "species guide")
        sleep(1); shot(app, "real-05-species")
    }

    /// How many listed places Apple has street-level imagery for. Prints numbers only and takes no picture.
    func testStreetImageryCoverage() {
        let app = launch("-countLookAround")
        let start = app.buttons["getStarted"]
        if start.waitForExistence(timeout: 10) { start.tap() }
        let result = app.staticTexts["lookAroundCount"]
        let done = expectation(for: NSPredicate(format: "label BEGINSWITH 'done'"), evaluatedWith: result)
        wait(for: [done], timeout: 240)
        print("STREET IMAGERY: \(result.label)")
    }
}
