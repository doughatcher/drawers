import XCTest

@MainActor
final class DrawerTests: XCTestCase {
    let app = XCUIApplication()
    func capture(_ name:String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    override func setUp() async throws {
        continueAfterFailure = false
        app.launchArguments=["-offline"]
        app.launch()
        XCTAssertTrue(app.buttons["Maps"].waitForExistence(timeout: 6))
    }

    func testNativeControls() throws {
        #if targetEnvironment(simulator)
        app.terminate()
        app.launchArguments=["-sampleHome"]
        app.launch()
        XCTAssertTrue(app.buttons["frontDoor"].waitForExistence(timeout:7))
        app.buttons["frontDoor"].tap()
        XCTAssertTrue(app.buttons["reviewDoor"].waitForExistence(timeout:6))
        XCTAssertFalse(app.buttons["confirmDoor"].exists)
        app.buttons["reviewDoor"].tap()
        XCTAssertTrue(app.buttons["confirmDoor"].waitForExistence(timeout:4))
        app.buttons["Cancel"].tap()
        app.buttons["Done"].tap()
        app.buttons["livingRoom"].tap()
        XCTAssertTrue(app.buttons["direct-steam"].waitForExistence(timeout:5))
        app.buttons["direct-steam"].tap()
        XCTAssertTrue(app.buttons["confirmHome"].waitForExistence(timeout:4))
        app.buttons["Cancel"].tap()
        app.buttons["Done"].tap()
        if app.buttons["car"].exists {app.buttons["car"].tap()}
        XCTAssertTrue(app.buttons["direct-warm"].waitForExistence(timeout:4))
        app.buttons["direct-warm"].tap()
        XCTAssertTrue(app.buttons["confirmHome"].waitForExistence(timeout:5))
        app.buttons["Cancel"].tap()
        #else
        throw XCTSkip("Preview on simulator only")
        #endif
    }

    func testReviewOnly() {
        if app.buttons["car"].exists { app.buttons["car"].tap() }
        XCTAssertTrue(app.buttons["warm"].waitForExistence(timeout: 3))
        capture("Tucson")
        app.buttons["warm"].tap()
        XCTAssertTrue(app.buttons["Run Shortcut"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.staticTexts["Warm Up My Car"].exists)
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["Run Shortcut"].waitForNonExistence(timeout: 3))
        if app.buttons["back"].exists { app.buttons["back"].tap() }
        XCTAssertTrue(app.buttons["lights"].waitForExistence(timeout: 3))
        app.buttons["lights"].tap()
        XCTAssertTrue(app.buttons["Run Shortcut"].waitForExistence(timeout: 3))
        app.buttons["Cancel"].tap()
    }

    func testDuoLayout() throws {
        let frame = app.windows.firstMatch.frame
        if frame.width >= 626 {
            XCTAssertTrue(app.buttons["displays"].isHittable)
            XCTAssertTrue(app.buttons["warm"].isHittable)
            capture("Unfolded")
        } else {
            XCTAssertTrue(app.buttons["car"].isHittable)
            capture("Folded")
        }
        XCTAssertTrue(app.buttons["Maps"].isHittable)
        XCTAssertTrue(app.buttons["lights"].isHittable)
    }

    func testLinksOnlyOfferReview() {
        #if targetEnvironment(simulator)
        app.open(URL(string:"drawers-start://review/unknown")!)
        XCTAssertFalse(app.buttons["Run Shortcut"].exists)
        app.open(URL(string:"drawers-start://review/lock?run=true")!)
        XCTAssertFalse(app.buttons["Run Shortcut"].exists)
        app.open(URL(string:"drawers-start://tucson")!)
        XCTAssertTrue(app.buttons["parkingReminder"].waitForExistence(timeout:5))
        XCTAssertFalse(app.buttons["Run Shortcut"].exists)
        XCTAssertFalse(app.buttons["confirmHome"].exists)
        app.open(URL(string:"drawers-start://review/cool")!)
        XCTAssertTrue(app.buttons["Run Shortcut"].waitForExistence(timeout:4))
        XCTAssertTrue(app.staticTexts["Cool down My Car"].exists)
        app.buttons["Cancel"].tap()
        #endif
    }

    func testCalendarLaunch() {
        #if targetEnvironment(simulator)
        app.buttons["Calendar"].tap()
        XCTAssertTrue(XCUIApplication(bundleIdentifier:"com.apple.mobilecal").wait(for:.runningForeground,timeout:6))
        app.activate()
        XCTAssertTrue(app.buttons["Calendar"].waitForExistence(timeout: 4))
        #endif
    }
}
