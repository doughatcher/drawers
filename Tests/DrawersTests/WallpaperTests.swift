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
