import XCTest
@testable import Drawers
final class DrawerTests: XCTestCase {
    func testMainDisplay() {
        XCTAssertEqual(Layout.frame(visible: CGRect(x:0,y:50,width:1512,height:899),desktopTop:982,percent:60),
                       CGRect(x:0,y:33,width:1512,height:539))
    }
    func testExternalAboveAndLeft() {
        XCTAssertEqual(Layout.frame(visible:CGRect(x:-1920,y:982,width:1920,height:1047),desktopTop:982,percent:70),
                       CGRect(x:-1920,y:-1047,width:1920,height:733))
    }
    func testLimits() {
        let r = CGRect(x:60,y:0,width:1140,height:800)
        XCTAssertEqual(Layout.frame(visible:r,desktopTop:830,percent:-1).height,280)
        XCTAssertEqual(Layout.frame(visible:r,desktopTop:830,percent:999),CGRect(x:60,y:30,width:1140,height:800))
    }
    func testChromeFitsDrawerOnBothScreens() {
        for visible in [CGRect(x:0,y:0,width:1512,height:949),CGRect(x:-1920,y:982,width:1920,height:1047)] {
            let outer = Layout.frame(visible:visible,desktopTop:982,percent:75)
            let window = Layout.inset(outer)
            XCTAssertEqual(Layout.outer(Layout.cocoa(window,top:982)),Layout.cocoa(outer,top:982))
            XCTAssertEqual(window.height,outer.height-43)
            XCTAssertEqual(window.width,outer.width-12)
            XCTAssertTrue(Layout.same(window,window.offsetBy(dx:0.5,dy:0.5)))
            XCTAssertFalse(Layout.same(window,outer))
        }
    }
}

import AppKit
import Carbon
final class ShortcutTests: XCTestCase {
    private func event(_ code: Int, _ flags: NSEvent.ModifierFlags) -> NSEvent {
        NSEvent.keyEvent(with:.keyDown, location:.zero, modifierFlags:flags, timestamp:0, windowNumber:0,
                         context:nil, characters:" ", charactersIgnoringModifiers:" ", isARepeat:false,
                         keyCode:UInt16(code))!
    }
    func testDefault() {
        XCTAssertEqual(Shortcut.from(event(kVK_Space,.control)),Shortcut.defaults[0])
        XCTAssertEqual(Shortcut.defaults[0].label,"⌃Space")
        XCTAssertEqual(Shortcut.defaults[1].label,"⌃⌥T")
    }
    func testValidation() {
        XCTAssertNil(Shortcut.from(event(kVK_Space,[])))
        XCTAssertNil(Shortcut.from(event(kVK_Space,.shift)))
        XCTAssertEqual(Shortcut.from(event(kVK_ANSI_Grave,[.control,.option])),.oldToggle)
    }
    func testDuplicateLeavesPriorBinding() {
        let domain = "DrawersTests.\(UUID())"
        let db = UserDefaults(suiteName:domain)!
        defer { db.removePersistentDomain(forName:domain) }
        let hotKeys = HotKeys(store:db)
        hotKeys.assign(Shortcut.defaults[1],to:0)
        XCTAssertEqual(hotKeys.keys[0],Shortcut.defaults[0])
        XCTAssertFalse(hotKeys.notice.isEmpty)
    }
    func testShortcutRoundTripAndOff() {
        let domain = "DrawersTests.\(UUID())"
        let db = UserDefaults(suiteName:domain)!
        defer { db.removePersistentDomain(forName:domain) }
        let hotKeys = HotKeys(store:db)
        let custom = Shortcut.from(event(kVK_F9,[.control,.option,.command]))!
        hotKeys.assign(custom,to:0)
        XCTAssertEqual(HotKeys(store:db).keys[0],custom)
        hotKeys.assign(.off,to:0)
        XCTAssertEqual(HotKeys(store:db).keys[0],.off)
        XCTAssertEqual(HotKeys(store:db).keys[1],Shortcut.defaults[1])
    }
}
final class TabTests: XCTestCase {
    func testSeparateTabsAndRememberChoice() {
        let domain = "DrawersTests.\(UUID())"
        let db = UserDefaults(suiteName:domain)!
        defer { db.removePersistentDomain(forName:domain) }
        let tabs = Tabs(store:db)
        XCTAssertEqual(tabs.active,.codex)
        tabs.change(.claude)
        tabs.select(1)
        let again = Tabs(store:db)
        XCTAssertEqual(again.active,.terminal)
        XCTAssertNil(again.active.url,"The shell must never launch an external application")
        again.select(0)
        XCTAssertEqual(again.active,.claude)
        again.change(.terminal)
        XCTAssertEqual(again.active,.claude)
        again.change(AppChoice(id:"com.example.Test",name:"Test"))
        XCTAssertEqual(Tabs(store:db).active.id,"com.example.Test")
    }
    func testToggleShortcut() {
        XCTAssertEqual(Shortcut.defaults[2].label,"⌃⇧Space")
    }
}

final class RimTests: XCTestCase {
    func testCreamFrameAndTransparentCenterInDarkMode() throws {
        let size = NSSize(width:600,height:400)
        let rim = CreamRim(frame:NSRect(origin:.zero,size:size))
        rim.appearance = NSAppearance(named:.darkAqua)
        rim.opening = NSRect(x:6,y:38,width:588,height:357)
        let rep = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:600,pixelsHigh:400,
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,
            bytesPerRow:0,bitsPerPixel:0))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:rep)
        rim.draw(rim.bounds)
        NSGraphicsContext.current?.flushGraphics()
        let cream = try XCTUnwrap(rep.colorAt(x:300,y:380)?.usingColorSpace(.sRGB))
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        let alpha = reduced ? 1 : MenuPalette.footerOpacity
        XCTAssertEqual(cream.alphaComponent,alpha,accuracy:0.005)
        XCTAssertEqual(cream.redComponent,233/255.0,accuracy:0.03)
        XCTAssertEqual(cream.greenComponent,226/255.0,accuracy:0.03)
        XCTAssertEqual(cream.blueComponent,207/255.0,accuracy:0.03)
        for point in [(1,180),(598,180)] {
            XCTAssertEqual(try XCTUnwrap(rep.colorAt(x:point.0,y:point.1)).alphaComponent,reduced ? 1 : MenuPalette.tintOpacity,accuracy:0.005)
        }
        XCTAssertEqual(rep.colorAt(x:300,y:180)?.alphaComponent,0)
        if !reduced {
            let transition = try XCTUnwrap(rep.colorAt(x:592,y:360)).alphaComponent
            XCTAssertGreaterThan(transition,MenuPalette.footerOpacity)
            XCTAssertLessThan(transition,MenuPalette.tintOpacity)
        }
        // The 8-bit gradient can dither by one level between adjacent rows.
        let top = try XCTUnwrap(rep.colorAt(x:300,y:0))
        let inset = try XCTUnwrap(rep.colorAt(x:300,y:3))
        XCTAssertEqual(top.alphaComponent,inset.alphaComponent,accuracy:1.1/255)
        XCTAssertEqual(top.brightnessComponent,inset.brightnessComponent,accuracy:0.02)
        XCTAssertEqual(top.alphaComponent,reduced ? 1 : MenuPalette.skyOpacity,accuracy:0.01)
        XCTAssertLessThan(MenuPalette.tintOpacity,MenuPalette.skyOpacity)
        XCTAssertLessThan(MenuPalette.footerOpacity,MenuPalette.tintOpacity)
        for x in [0,599] {
            XCTAssertEqual(rep.colorAt(x:x,y:399)?.alphaComponent,0)
            XCTAssertGreaterThan(try XCTUnwrap(rep.colorAt(x:x,y:0)).alphaComponent,0)
        }
    }

    func testFrostDoesNotBlurInsideTheOpening() throws {
        let rim = CreamRim(frame:NSRect(x:0,y:0,width:600,height:400))
        rim.opening = NSRect(x:6,y:38,width:588,height:357)
        let data = try XCTUnwrap(rim.materialMask().tiffRepresentation)
        let rep = try XCTUnwrap(NSBitmapImageRep(data:data))
        let scale = rep.pixelsWide / 600
        for (x,y) in [(1,200),(300,1),(300,370),(300,395),(596,210)] {
            let alpha = try XCTUnwrap(rep.colorAt(x:x*scale,y:y*scale)).alphaComponent
            XCTAssertEqual(alpha,1,"Only the cream tint may fade")
        }
        for (x,y) in [(300,9),(300,200),(300,350),(1,399),(598,399)] {
            XCTAssertEqual(rep.colorAt(x:x*scale,y:y*scale)?.alphaComponent,0)
        }
    }

    func testTabContrast() {
        func luminance(_ color:NSColor) -> CGFloat {
            func channel(_ v:CGFloat) -> CGFloat { pow((v + 0.055) / 1.055, 2.4) }
            return 0.2126 * channel(color.redComponent) + 0.7152 * channel(color.greenComponent) + 0.0722 * channel(color.blueComponent)
        }
        for bg in [MenuPalette.cream,MenuPalette.selectedFill] {
            for fg in [MenuPalette.activeInk,MenuPalette.idleInk] {
                XCTAssertGreaterThan((luminance(bg)+0.05)/(luminance(fg)+0.05),4.5)
            }
        }
    }
}

final class StatusControlsTests: XCTestCase {
    func testPromptOnVisibleSide() {
        let bounds = CGRect(x:0,y:0,width:StatusControls.width,height:25)
        let right = StatusControls.promptRect(in:bounds,ltr:true)
        let left = StatusControls.promptRect(in:bounds,ltr:false)
        XCTAssertEqual(right.minX,bounds.midX)
        XCTAssertEqual(left.maxX,bounds.midX)
        XCTAssertEqual(right.union(left),bounds)
    }

    func testPromptRemainsInBothStates() throws {
        for state in ["chevron.left","chevron.right","ellipsis"] {
            let item = StatusControls.image(chevron:state,ltr:true)
            XCTAssertTrue(item.isTemplate)
            let rep = try XCTUnwrap(NSBitmapImageRep(data:try XCTUnwrap(item.tiffRepresentation)))
            for half in [0,1] {
                let start = half * rep.pixelsWide / 2
                let end = start + rep.pixelsWide / 2
                let ink = (start..<end).reduce(0) { sum, x in
                    sum + (0..<rep.pixelsHigh).filter { y in (rep.colorAt(x:x,y:y)?.alphaComponent ?? 0) > 0.2 }.count
                }
                XCTAssertGreaterThan(ink,5,"Missing symbol in \(state)")
                for y in 0..<rep.pixelsHigh {
                    XCTAssertEqual(rep.colorAt(x:start,y:y)?.alphaComponent,0)
                    XCTAssertEqual(rep.colorAt(x:end-1,y:y)?.alphaComponent,0)
                }
            }
        }
    }
}

final class ShellTests: XCTestCase {
    func testAccountShellAndTerminalSettings() {
        let shell = ShellConfiguration.login
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath:shell.executable))
        XCTAssertEqual(shell.directory,NSHomeDirectory())
        XCTAssertEqual(shell.arguments,["-l"])
        XCTAssertTrue(shell.environment.contains("TERM=xterm-256color"))
        XCTAssertTrue(shell.environment.contains("SHELL=\(shell.executable)"))
        XCTAssertTrue(shell.environment.contains("TERM_PROGRAM=Drawers"))
    }
}

final class PaneTests: XCTestCase {
    func testLocalShortcuts() {
        func command(_ key:String,_ modifiers:NSEvent.ModifierFlags,code:UInt16 = 0) -> ShellAction? {
            let event = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:modifiers,timestamp:0,
                windowNumber:0,context:nil,characters:key,charactersIgnoringModifiers:key,isARepeat:false,keyCode:code)!
            return ShellAction.shortcut(event)
        }
        XCTAssertNil(command("d",.control))
        XCTAssertNil(command("c",.command))
        XCTAssertNil(command("d",[]))
        XCTAssertEqual(command("d",.command),.splitRight)
        XCTAssertEqual(command("D",[.command,.shift]),.splitBottom)
        XCTAssertEqual(command("t",.command),.newTab)
        XCTAssertEqual(command("w",.command),.closePane)
        XCTAssertEqual(command("W",[.command,.shift]),.closeTab)
        XCTAssertEqual(command("2",.command),.select(1))
        XCTAssertEqual(command("\t",.control,code:48),.nextTab)
        XCTAssertEqual(command("\t",[.control,.shift],code:48),.previousTab)
    }

    func testSplitLimits() {
        let wide = CGSize(width:640,height:120)
        let tall = CGSize(width:300,height:380)
        XCTAssertTrue(SplitDirection.right.fits(wide))
        XCTAssertFalse(SplitDirection.bottom.fits(wide))
        XCTAssertFalse(SplitDirection.right.fits(tall))
        XCTAssertTrue(SplitDirection.bottom.fits(tall))
    }

    @MainActor func testNestedSplitAndRemoval() async {
        _ = NSApplication.shared
        let drawer = TerminalDrawer(chrome:DrawerChrome())
        let tab = ShellTab(number:1,size:CGSize(width:1200,height:640),delegate:drawer)
        let original = tab.active
        guard let top = tab.split(.right,delegate:drawer), let bottom = tab.split(.bottom,delegate:drawer)
        else { return XCTFail("Split unexpectedly refused") }
        XCTAssertEqual(tab.panes.count,3)
        XCTAssertTrue(tab.active === bottom)
        XCTAssertLessThan(original.convert(original.bounds,to:tab).midX,top.convert(top.bounds,to:tab).midX)
        XCTAssertGreaterThan(top.convert(top.bounds,to:tab).midY,bottom.convert(bottom.bounds,to:tab).midY)
        tab.removePane(top)
        XCTAssertTrue(tab.active === bottom)
        XCTAssertEqual(bottom.frame.height,tab.bounds.height)
        tab.removePane(bottom)
        XCTAssertTrue(tab.active === original)
        XCTAssertEqual(original.frame,tab.bounds)
    }

    @MainActor func testLongTabListReservesToolSpace() async {
        XCTAssertEqual(DrawerStrip.listWidth(count:1,available:200),94)
        XCTAssertEqual(DrawerStrip.listWidth(count:20,available:311),311)
        XCTAssertEqual(DrawerStrip.listWidth(count:20,available:-5),0)
    }
}

final class InteractionTests: XCTestCase {
    func testForceClickIsConsumedOnlyOnce() {
        var input = ClickPressure()
        for stage in [1,2,2,1,0] { input.observe(stage) }
        XCTAssertTrue(input.consume())
        XCTAssertFalse(input.consume())
        input.observe(2)
        input.begin()
        input.observe(1)
        XCTAssertFalse(input.consume())
    }

    func testTopAnchoredResizeAcrossDisplays() {
        let drag = DrawerDrag(visible:CGRect(x:-1600,y:1000,width:1600,height:800),startY:1202,startHeight:600)
        XCTAssertEqual(drag.percent(at:1202),75)
        XCTAssertEqual(drag.percent(at:100),100)
        XCTAssertEqual(drag.percent(at:1900),35)
        XCTAssertEqual(drag.target(at:1242,desktopTop:1000),CGRect(x:-1594,y:-795,width:1588,height:517))
        XCTAssertEqual(drag.target(at:1110,desktopTop:1000).minY,-795)
    }
}

final class SideDragTests: XCTestCase {
    func testBothEdgesOnExternalScreen() {
        let screen = CGRect(x:-1600,y:900,width:1600,height:800)
        let outer = CGRect(x:-1550,y:1100,width:1500,height:600)
        for left in [true,false] {
            let d = SideDrag(visible:screen,outer:outer,startX:left ? -1547 : -53,left:left)
            let gap = d.gap(at:d.startX+(left ? 80 : -80))
            XCTAssertEqual(gap,130)
            let result = Layout.outer(Layout.cocoa(d.target(gap:gap,desktopTop:900),top:900))
            XCTAssertEqual(result.midX,screen.midX)
            XCTAssertEqual(result.width,1340)
            XCTAssertEqual(result.minY,outer.minY)
            XCTAssertEqual(d.gap(at:d.startX+(left ? -200 : 200)),0)
        }
    }
    func testClampAndHeightChange() {
        let screen = CGRect(x:40,y:0,width:1400,height:900)
        let drag = DrawerDrag(visible:screen,startY:100,startHeight:600,padding:87)
        let result = Layout.outer(Layout.cocoa(drag.target(at:110,desktopTop:933),top:933))
        XCTAssertEqual(result,CGRect(x:127,y:310,width:1226,height:590))
        XCTAssertEqual(Layout.frame(visible:screen,desktopTop:933,percent:70,padding:1000).width,600)
        XCTAssertEqual(Layout.clamp(99,in:CGRect(x:0,y:0,width:520,height:600)),0)
    }
}

final class TerminalInputTests: XCTestCase {
    func testQuotesPathsWithoutShellExpansion() {
        let paths = ["/tmp/a b.png","/tmp/it's $(echo me) !;.txt","/tmp/🦊"].map { URL(fileURLWithPath:$0) }
        XCTAssertEqual(ShellPaths.arguments(paths), "'/tmp/a b.png' '/tmp/it'\\''s $(echo me) !;.txt' '/tmp/🦊' ")
    }
    func testRejectControlsAndRemoteURLs() {
        XCTAssertNil(ShellPaths.arguments([]))
        for name in ["a\nb","a\rb","a\u{1b}[201~","a\tb"] {
            XCTAssertNil(ShellPaths.arguments([URL(fileURLWithPath:"/tmp/"+name)]))
        }
        XCTAssertNil(ShellPaths.arguments([URL(string:"https://example.org/photo")!]))
    }
    @MainActor func testPrivateImageDropAndCleanup() throws {
        let store = TerminalDrops()
        let board = NSPasteboard.withUniqueName()
        defer { store.cleanup(); board.releaseGlobally() }
        let bitmap = try XCTUnwrap(NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:4,pixelsHigh:4,
            bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0))
        board.setData(try XCTUnwrap(bitmap.representation(using:.png,properties:[:])),forType:.png)
        let path = String(try XCTUnwrap(store.read(board)).dropFirst().dropLast(2))
        XCTAssertNotNil(NSImage(contentsOfFile:path))
        store.cleanup()
        XCTAssertFalse(FileManager.default.fileExists(atPath:path))
    }
    @MainActor func testFileListAndSourcePreservation() {
        let store = TerminalDrops()
        let board = NSPasteboard.withUniqueName()
        defer { store.cleanup(); board.releaseGlobally() }
        let urls = ["/tmp/photo 1.png","/tmp/folder"].map { URL(fileURLWithPath:$0) }
        board.writeObjects(urls as [NSURL])
        let revision = board.changeCount
        XCTAssertEqual(store.read(board),ShellPaths.arguments(urls))
        XCTAssertEqual(revision,board.changeCount)
    }
}
