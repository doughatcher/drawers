import AppKit

enum Constant {
    static var isUsingLTRLanguage: Bool { NSApp.userInterfaceLayoutDirection == .leftToRight }
}

enum Layout {
    static func frame(visible: CGRect, desktopTop: CGFloat, percent: Int, padding: CGFloat = 0) -> CGRect {
        let gap = clamp(padding, in:visible)
        return CGRect(x: visible.minX+gap, y: desktopTop - visible.maxY,
               width: visible.width-2*gap, height: (visible.height * CGFloat(min(100, max(35, percent))) / 100).rounded())
    }
    static func clamp(_ padding:CGFloat, in visible:CGRect) -> CGFloat {
        min(max(0,padding.rounded()), max(0,floor((visible.width-600)/2)))
    }
    static let side: CGFloat = 6
    static let topInset: CGFloat = 5
    static let tabBar: CGFloat = 38
    static func inset(_ r:CGRect) -> CGRect {
        CGRect(x:r.minX+side,y:r.minY+topInset,width:r.width-2*side,height:r.height-tabBar-topInset)
    }
    static func outer(_ cocoa:CGRect) -> CGRect {
        CGRect(x:cocoa.minX-side,y:cocoa.minY-tabBar,width:cocoa.width+2*side,height:cocoa.height+tabBar+topInset)
    }
    static func cocoa(_ r:CGRect,top:CGFloat) -> CGRect {
        CGRect(x:r.minX,y:top-r.maxY,width:r.width,height:r.height)
    }
    static func same(_ a:CGRect, _ b:CGRect) -> Bool {
        abs(a.minX-b.minX)<1.1 && abs(a.minY-b.minY)<1.1 && abs(a.width-b.width)<1.1 && abs(a.height-b.height)<1.1
    }
    // Only bridge the reserved strip on the drawer's own display. Keep
    // the inset body, resize handles and terminal outside the menu band.
    static func menuBand(outer:CGRect, screen:CGRect, visible:CGRect) -> CGRect? {
        let height = screen.maxY-visible.maxY
        guard height > 0, !outer.isEmpty, abs(outer.maxY-visible.maxY) <= 1,
              outer.intersects(visible) else { return nil }
        return CGRect(x:screen.minX,y:visible.maxY,width:screen.width,height:height)
    }
    static func screen(for frame:CGRect) -> NSScreen? {
        guard let top = NSScreen.screens.first?.frame.maxY else { return nil }
        let center = CGPoint(x:frame.midX,y:top-frame.midY)
        return NSScreen.screens.first { $0.frame.contains(center) }
    }
    static func target(percentage: Int, display:NSScreen? = nil) -> CGRect? {
        let screens = NSScreen.screens
        guard let primary = screens.first,
              let screen = display ?? screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return nil }
        return inset(frame(visible: screen.visibleFrame, desktopTop: primary.frame.maxY, percent: percentage,
                           padding:CGFloat(UserDefaults.standard.double(forKey:"sidePadding"))))
    }
}

struct DrawerDrag {
    let visible: CGRect
    let startY: CGFloat
    let startHeight: CGFloat
    var padding: CGFloat = 0
    func height(at y:CGFloat) -> CGFloat {
        min(visible.height,max((visible.height*0.35).rounded(),(startHeight+startY-y).rounded()))
    }
    func percent(at y:CGFloat) -> Int {
        min(100,max(35,Int((height(at:y)*100/max(1,visible.height)).rounded())))
    }
    func target(at y:CGFloat,desktopTop:CGFloat) -> CGRect {
        Layout.inset(CGRect(x:visible.minX+padding,y:desktopTop-visible.maxY,width:visible.width-2*padding,height:height(at:y)))
    }
}

struct SideDrag {
    let visible: CGRect
    let outer: CGRect
    let startX: CGFloat
    let left: Bool

    func gap(at x: CGFloat) -> CGFloat {
        Layout.clamp((visible.width-outer.width)/2 + (left ? x-startX : startX-x), in:visible)
    }
    func target(gap:CGFloat, desktopTop:CGFloat) -> CGRect {
        Layout.inset(CGRect(x:visible.minX+gap,y:desktopTop-outer.maxY,
                            width:visible.width-2*gap,height:outer.height))
    }
}
