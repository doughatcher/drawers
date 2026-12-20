import AppKit
import XCTest
@testable import Drawers

final class WallpaperTests: XCTestCase {
    private func palette(_ sky:NSColor, _ ground:NSColor, aspect:CGFloat = 1) throws -> DrawerTint {
        let c = try XCTUnwrap(CGContext(data:nil,width:100,height:100,bitsPerComponent:8,bytesPerRow:0,
            space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue))
        c.setFillColor(ground.cgColor)
        c.fill(CGRect(x:0,y:0,width:100,height:100))
        c.setFillColor(sky.cgColor)
        c.fill(CGRect(x:0,y:90,width:100,height:10))
        return try XCTUnwrap(DrawerTint.sample(try XCTUnwrap(c.makeImage()),aspect:aspect))
    }
    func testLightSkyKeepsDarkTextOverDarkLandscape() throws {
        let tint = try palette(MenuPalette.cream,.black)
        XCTAssertFalse(tint.dark)
        XCTAssertGreaterThan(tint.color.redComponent,tint.color.blueComponent)
        XCTAssertLessThan(tint.active.brightnessComponent,0.3)
    }
    func testDarkSkyUsesLightText() throws {
        let tint = try palette(MenuPalette.rgb(0x183357),.white)
        XCTAssertTrue(tint.dark)
        XCTAssertGreaterThan(tint.color.blueComponent,tint.color.redComponent)
        XCTAssertGreaterThan(tint.idle.brightnessComponent,0.8)
    }
    func testWideDisplayUsesVisibleCrop() throws {
        XCTAssertTrue(try palette(.white,.black,aspect:2).dark)
    }
    func testLabelsStayReadableAcrossNeutralWallpapers() throws {
        func l(_ color:NSColor) -> CGFloat {
            let c = color.usingColorSpace(.sRGB)!
            func channel(_ v:CGFloat) -> CGFloat { v <= 0.04045 ? v/12.92 : pow((v+0.055)/1.055,2.4) }
            return 0.2126*channel(c.redComponent)+0.7152*channel(c.greenComponent)+0.0722*channel(c.blueComponent)
        }
        for n in 0...20 {
            let tint = try palette(NSColor(white:CGFloat(n)/20,alpha:1),.white)
            for ink in [tint.active,tint.idle] {
                let a = l(tint.color), b = l(ink)
                XCTAssertGreaterThan((max(a,b)+0.05)/(min(a,b)+0.05),4.5)
            }
        }
    }
    func testRemoteWallpaperIsNeverFetched() {
        XCTAssertNil(DrawerTint.read(URL(string:"https://example.invalid/sky.jpg")!,aspect:1))
    }
}

final class MenuBarTests: XCTestCase {
    private let screen = CGRect(x:0,y:0,width:1512,height:982)
    private let visible = CGRect(x:0,y:0,width:1512,height:949)

    func testFullMenuWidthForAnyDrawerInset() {
        let band = CGRect(x:0,y:949,width:1512,height:33)
        for padding:CGFloat in [0,14,72,300] {
            let outer = CGRect(x:padding,y:199,width:1512-2*padding,height:750)
            XCTAssertEqual(Layout.menuBand(outer:outer,screen:screen,visible:visible),band)
        }
    }

    func testMenuBandFollowsSecondaryDisplayAndSideDock() {
        let secondary = CGRect(x:-1920,y:200,width:1920,height:1080)
        let desk = CGRect(x:-1850,y:200,width:1850,height:1056)
        XCTAssertEqual(Layout.menuBand(outer:desk,screen:secondary,visible:desk),
                       CGRect(x:-1920,y:1256,width:1920,height:24))
    }

    func testNoBandOverFullScreenOrDetachedApp() {
        XCTAssertNil(Layout.menuBand(outer:screen,screen:screen,visible:screen))
        XCTAssertNil(Layout.menuBand(outer:visible.offsetBy(dx:0,dy:-15),screen:screen,visible:visible))
        XCTAssertNil(Layout.menuBand(outer:visible.offsetBy(dx:1512,dy:0),screen:screen,visible:visible))
    }

    func testShuffleUsesStatusAppearanceIndependentlyOfSystemTheme() throws {
        for _ in 0..<8 {
            for name in [NSAppearance.Name.vibrantDark,.vibrantLight,.aqua,.darkAqua] {
                let tone = DrawerTint.menu(try XCTUnwrap(NSAppearance(named:name)))
                XCTAssertEqual(tone.dark,name == .vibrantDark || name == .darkAqua)
                XCTAssertEqual(tone.active.brightnessComponent > 0.5,tone.dark)
            }
        }
    }
}
