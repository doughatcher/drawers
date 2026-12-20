import XCTest

@MainActor
final class RemoteTests: XCTestCase {
    let remote = XCUIRemote.shared
    let app = XCUIApplication()
    func testShelfOnCleanSimulator() throws {
        #if targetEnvironment(simulator)
        guard ProcessInfo.processInfo.environment["DRAWERS_TEST_SHELF"] == "1" else {
            throw XCTSkip("Requires a dedicated simulator with Drawers immediately after Settings.")
        }
        app.launchArguments=["-fixture"]
        app.launch()
        XCTAssertTrue(app.buttons["warm"].waitForExistence(timeout:8))
        remote.press(.home)
        XCTAssertTrue(app.wait(for:.runningBackground,timeout:8) || app.state == .runningBackgroundSuspended)
        remote.press(.left)
        remote.press(.right)
        Thread.sleep(forTimeInterval:2)
        let capture=XCTAttachment(screenshot:XCUIScreen.main.screenshot())
        capture.name="Top Shelf"
        capture.lifetime = .keepAlways
        add(capture)
        remote.press(.up)
        remote.press(.select)
        XCTAssertTrue(app.buttons["doorBack"].waitForExistence(timeout:8))
        XCTAssertFalse(app.buttons["confirmDoor"].exists)
        #else
        throw XCTSkip("Simulator only")
        #endif
    }
    func testRemoteReview() throws {
        #if targetEnvironment(simulator)
        continueAfterFailure = false
        app.launchArguments = ["-fixture"]
        app.launch()
        XCTAssertTrue(app.buttons["warm"].waitForExistence(timeout:8))
        XCTAssertTrue(app.buttons["warm"].hasFocus)
        remote.press(.right)
        XCTAssertTrue(app.buttons["cool"].hasFocus)
        remote.press(.select)
        XCTAssertTrue(app.buttons["dismissReview"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["dismissReview"].hasFocus)
        XCTAssertTrue(app.buttons["confirmAction"].exists)
        remote.press(.select)
        XCTAssertTrue(app.buttons["dismissReview"].waitForNonExistence(timeout:5))
        XCTAssertTrue(app.buttons["cool"].hasFocus)
        #else
        throw XCTSkip("Use the simulator for vehicle review.")
        #endif
    }

    func testInputReview() throws {
        #if targetEnvironment(simulator)
        continueAfterFailure=false
        app.launchArguments=["-fixture"]
        app.launch()
        XCTAssertTrue(app.buttons["warm"].waitForExistence(timeout:8))
        XCTAssertTrue(app.buttons["warm"].hasFocus)
        for _ in 0..<4 {remote.press(.right)}
        if app.buttons["entrance"].hasFocus {remote.press(.up)}
        XCTAssertTrue(app.buttons["steam"].hasFocus)
        remote.press(.right)
        XCTAssertTrue(app.buttons["nintendo"].hasFocus)
        remote.press(.select)
        XCTAssertTrue(app.buttons["dismissReview"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["dismissReview"].hasFocus)
        XCTAssertTrue(app.staticTexts["This pauses Apple TV and selects HDMI 3."].exists)
        remote.press(.select)
        XCTAssertTrue(app.buttons["dismissReview"].waitForNonExistence(timeout:5))
        XCTAssertTrue(app.buttons["nintendo"].hasFocus)
        remote.press(.right)
        XCTAssertTrue(app.buttons["tvOff"].hasFocus)
        #else
        throw XCTSkip("Use a simulator to review inputs.")
        #endif
    }

    func testEntranceReview() throws {
        #if targetEnvironment(simulator)
        continueAfterFailure=false
        app.launchArguments=["-fixture","-entrance"]
        app.launch()
        XCTAssertTrue(app.buttons["doorReview"].waitForExistence(timeout:8))
        XCTAssertTrue(app.buttons["doorbell"].exists)
        if app.buttons["doorBack"].hasFocus { remote.press(.down) }
        XCTAssertTrue(app.buttons["doorReview"].hasFocus)
        remote.press(.select)
        XCTAssertTrue(app.buttons["doorCancel"].waitForExistence(timeout:5))
        XCTAssertTrue(app.buttons["doorCancel"].hasFocus)
        XCTAssertTrue(app.buttons["confirmDoor"].exists)
        remote.press(.select)
        XCTAssertTrue(app.buttons["doorCancel"].waitForNonExistence(timeout:5))
        XCTAssertTrue(app.buttons["doorReview"].exists)
        #else
        throw XCTSkip("Review only on the simulated door.")
        #endif
    }
    func testRemoteGame() throws {
        guard ProcessInfo.processInfo.environment["DRAWERS_TEST_LIVE"] == "1" else {
            throw XCTSkip("Use an approved game-only test device.")
        }
        continueAfterFailure = false
        app.launch()
        XCTAssertTrue(app.buttons["game"].waitForExistence(timeout:12))
        if app.buttons["entrance"].hasFocus {remote.press(.right)}
        XCTAssertTrue(app.buttons["game"].hasFocus)
        remote.press(.right)
        XCTAssertTrue(app.buttons["refresh"].hasFocus)
        remote.press(.select)
        XCTAssertTrue(app.staticTexts["feedback"].waitForExistence(timeout:6))
        remote.press(.left)
        XCTAssertTrue(app.buttons["game"].hasFocus)
        remote.press(.select)
        XCTAssertTrue(app.buttons["cell4"].waitForExistence(timeout:6))
        let focus = NSPredicate(format:"hasFocus == true")
        let ready=XCTNSPredicateExpectation(predicate:focus,object:app.buttons["cell4"])
        XCTAssertEqual(XCTWaiter.wait(for:[ready],timeout:6),.completed)
        remote.press(.select)
        let moved=XCTNSPredicateExpectation(predicate:NSPredicate(format:"label CONTAINS 'X'"),object:app.buttons["cell4"])
        XCTAssertEqual(XCTWaiter.wait(for:[moved],timeout:6),.completed)
        let shot = XCTAttachment(screenshot:app.screenshot())
        shot.name="Shared board"
        shot.lifetime = .keepAlways
        add(shot)
        remote.press(.menu)
        XCTAssertTrue(app.buttons["game"].waitForExistence(timeout:5))
    }
}
