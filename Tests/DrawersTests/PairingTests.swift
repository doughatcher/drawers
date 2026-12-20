import AppKit
import XCTest
@testable import Drawers

final class PairingTests: XCTestCase {
    private let rect = CGRect(x:6,y:38,width:1500,height:763)
    private var state = WindowPairing()

    private func start() {
        XCTAssertEqual(state.update(.focused(rect),visible:false,now:0),.attach(rect))
    }

    func testStaleActivationCannotReverseAClosingSlide() {
        XCTAssertFalse(WindowPairing.settled(since:8,now:8.025))
        XCTAssertFalse(WindowPairing.settled(since:8,now:8.19))
        XCTAssertTrue(WindowPairing.settled(since:8,now:8.4))
    }

    func testStableFrameDoesNotReorderWindows() {
        start()
        XCTAssertEqual(state.update(.focused(rect),visible:true,now:1),.wait)
    }
    func testLostPanelReattachesAtUnchangedBounds() {
        start()
        XCTAssertEqual(state.update(.focused(rect),visible:false,now:0.1),.attach(rect))
        XCTAssertEqual(state.update(.focused(rect),visible:true,now:0.15),.wait)
    }
    func testSpaceChangeRefreshesEvenWhenVisibilityIsStale() {
        start()
        XCTAssertEqual(state.update(.focused(rect),visible:true,now:1,force:true),.attach(rect))
    }
    func testMoveFollowsActualFrame() {
        start()
        let moved = rect.offsetBy(dx:-1600,dy:-120)
        XCTAssertEqual(state.update(.focused(moved),visible:true,now:0.1),.attach(moved))
    }
    func testSingleAXTimeoutDoesNotFlash() {
        start()
        XCTAssertEqual(state.update(.unavailable,visible:true,now:0.03),.wait)
        XCTAssertEqual(state.update(.focused(rect),visible:true,now:0.06),.wait)
        XCTAssertEqual(state.update(.unavailable,visible:true,now:0.3),.wait)
        XCTAssertEqual(state.frame,rect)
    }
    func testExtendedOutageDetachesAndThenRecovers() {
        start()
        XCTAssertEqual(state.update(.unavailable,visible:true,now:0.01),.wait)
        XCTAssertEqual(state.update(.unavailable,visible:true,now:0.25),.detach)
        XCTAssertEqual(state.update(.unavailable,visible:false,now:0.6),.wait)
        XCTAssertEqual(state.update(.focused(rect),visible:false,now:1),.attach(rect))
    }
    func testOtherFocusedWindowImmediatelyDetaches() {
        start()
        XCTAssertEqual(state.update(.background,visible:true,now:0.02),.detach)
        XCTAssertEqual(state.update(.background,visible:false,now:0.03,force:true),.wait)
        XCTAssertEqual(state.update(.focused(rect),visible:false,now:0.08),.attach(rect))
    }
    func testDestroyedWindowEndsSession() {
        start()
        XCTAssertEqual(state.update(.closed,visible:true,now:0.02),.finish)
        XCTAssertNil(state.frame)
    }
    func testBorderlessGameAndRegularWindowsOnDifferentScreens() {
        let visible = CGRect(x:0,y:33,width:1512,height:949)
        XCTAssertTrue(WindowPairing.coversDisplay(visible,visible:visible))
        XCTAssertTrue(WindowPairing.coversDisplay(CGRect(x:0,y:0,width:1512,height:982),visible:visible))
        XCTAssertFalse(WindowPairing.coversDisplay(rect,visible:visible))
        XCTAssertFalse(WindowPairing.coversDisplay(visible.offsetBy(dx:1512,dy:0),visible:visible))
        XCTAssertFalse(WindowPairing.coversDisplay(visible,visible:.zero))
    }
}

import ScreenCaptureKit

final class SlideTests: XCTestCase {
    private let rect = CGRect(x:6,y:38,width:1500,height:906)
    private func candidate(pid:pid_t = 123, bundle:String = "com.openai.codex",
                           offset:CGFloat = 0, layer:Int = 0, visible:Bool = true) -> SlideTarget.Candidate {
        .init(pid:pid,bundleID:bundle,frame:rect.offsetBy(dx:offset,dy:0),layer:layer,onScreen:visible)
    }
    func testMatchesOnlyTheFocusedCodexGeometry() {
        let target = SlideTarget(pid:123,frame:rect)
        let others = [candidate(pid:321), candidate(bundle:"another.app"), candidate(offset:20),
                      candidate(layer:2), candidate(visible:false)]
        XCTAssertNil(target.match(others))
        XCTAssertEqual(target.match(others+[candidate()]),others.count)
    }
    func testAmbiguousWindowsSkipCapture() {
        XCTAssertNil(SlideTarget(pid:123,frame:rect).match([candidate(),candidate()]))
    }
    func testNoFilesOrExtraWindowsInSnapshot() {
        let config = CodexSlide.configuration(frame:rect,scale:2)
        XCTAssertNil(config.fileURL)
        XCTAssertFalse(config.includeChildWindows)
        XCTAssertFalse(config.showsCursor)
        XCTAssertTrue(config.ignoreShadows)
        XCTAssertEqual(config.width,3000)
        XCTAssertEqual(config.height,1812)
    }
    func testSingleStillIsBoundedOnLargeDisplays() {
        let config = CodexSlide.configuration(frame:CGRect(x:0,y:0,width:6016,height:3384),scale:2)
        XCTAssertEqual(config.width,3200)
        XCTAssertEqual(config.height,1800)
        XCTAssertEqual(CodexSlide.lifetime,120)
    }
}

final class DesktopFocusTests: XCTestCase {
    let desktop = CGRect(x:0,y:33,width:1512,height:949)
    let normal = CGRect(x:26,y:38,width:1460,height:707)
    func testGameNeverReactivatedEvenIfItsWindowHasMoved() {
        for windows in [[],[desktop],[normal]] {
            XCTAssertEqual(WindowPairing.destination(ownsFocus:true,fromFullScreen:true,windows:windows,visible:desktop),.desktop)
        }
    }
    func testPreviousAppOnAnotherSpaceOrDisplayCannotPullFocus() {
        for windows in [[],[normal.offsetBy(dx:1512,dy:0)],[desktop,normal]] {
            XCTAssertEqual(WindowPairing.destination(ownsFocus:true,fromFullScreen:false,windows:windows,visible:desktop),.desktop)
        }
    }
    func testWindowOnSameDesktopGetsFocusBack() {
        XCTAssertEqual(WindowPairing.destination(ownsFocus:true,fromFullScreen:false,windows:[normal],visible:desktop),.previous)
    }
    func testNeverOverrideAnAppChosenDuringDismissal() {
        for full in [true,false] {
            XCTAssertEqual(WindowPairing.destination(ownsFocus:false,fromFullScreen:full,windows:[normal],visible:desktop),.unchanged)
        }
    }
    func testFrozenSurfaceRepairRequiresActiveHiddenAndMatchingWindow() {
        XCTAssertTrue(WindowPairing.needsUnhide(active:true,hidden:true,frame:normal,windows:[normal]))
        XCTAssertFalse(WindowPairing.needsUnhide(active:false,hidden:true,frame:normal,windows:[normal]))
        XCTAssertFalse(WindowPairing.needsUnhide(active:true,hidden:false,frame:normal,windows:[normal]))
        XCTAssertFalse(WindowPairing.needsUnhide(active:true,hidden:true,frame:normal,windows:[]))
        XCTAssertFalse(WindowPairing.needsUnhide(active:true,hidden:true,frame:normal,windows:[desktop]))
    }
}
