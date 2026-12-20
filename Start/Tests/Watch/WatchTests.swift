import XCTest

@MainActor
final class WatchTests:XCTestCase {
    func testParkingAccessWithoutBridge() throws {
        #if targetEnvironment(simulator)
        let app=XCUIApplication()
        app.launchArguments=["-offline"]
        app.launch()
        let room=app.buttons["launch-Living Room"]
        XCTAssertTrue(room.waitForExistence(timeout:8))
        room.tap()
        let status=app.buttons["Status"]
        XCTAssertTrue(status.waitForExistence(timeout:5))
        if !status.isHittable {app.swipeUp()}
        status.tap()
        XCTAssertTrue(app.buttons["Parked here"].waitForExistence(timeout:5) ||
                      app.buttons["Cancel reminder"].exists)
        XCTAssertFalse(app.buttons["confirmHome"].exists)
        #else
        throw XCTSkip("Simulator only")
        #endif
    }

    func testNowPlayingLaunch() {
        let app=XCUIApplication()
        app.launchArguments=["-sampleHome"]
        app.launch()
        XCTAssertTrue(app.buttons["launch-Music"].waitForExistence(timeout:8))
        app.buttons["launch-Music"].tap()
        XCTAssertTrue(app.descendants(matching:.any)["Open Music"].waitForExistence(timeout:6))
    }
    func testHomeReview() throws {
        #if targetEnvironment(simulator)
        let app=XCUIApplication()
        app.launchArguments=["-sampleHome"]
        app.launch()
        XCTAssertTrue(app.buttons["launch-Tucson"].waitForExistence(timeout:8))
        app.buttons["launch-Tucson"].tap()
        XCTAssertTrue(app.buttons["direct-warm"].waitForExistence(timeout:8))
        XCTAssertTrue(app.buttons["direct-lock"].isHittable)
        app.buttons["direct-lock"].tap()
        XCTAssertTrue(app.buttons["confirmHome"].waitForExistence(timeout:4))
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.buttons["confirmHome"].waitForNonExistence(timeout:5))
        #else
        throw XCTSkip("No hardware commands")
        #endif
    }
    func testWatchHandoff() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments=["-offline"]
        app.launch()
        XCTAssertTrue(app.buttons["launch-Tucson"].waitForExistence(timeout:8))
        app.buttons["launch-Tucson"].tap()
        XCTAssertTrue(app.buttons["warm"].waitForExistence(timeout:7))
        XCTAssertTrue(app.buttons["lock"].isHittable)
        app.buttons["lock"].tap()
        XCTAssertTrue(app.staticTexts["Lock My Car"].waitForExistence(timeout:4))
        let shot = XCTAttachment(screenshot:app.screenshot())
        shot.name = "Watch review"
        shot.lifetime = .keepAlways
        add(shot)
    }
}
