import AppKit

enum Constant {
    static var isUsingLTRLanguage: Bool { NSApp.userInterfaceLayoutDirection == .leftToRight }
}

enum Layout {
    static func frame(visible: CGRect, desktopTop: CGFloat, percent: Int) -> CGRect {
        CGRect(x: visible.minX, y: desktopTop - visible.maxY,
               width: visible.width, height: (visible.height * CGFloat(min(100, max(35, percent))) / 100).rounded())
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
    static func target(percentage: Int) -> CGRect? {
        let screens = NSScreen.screens
        guard let primary = screens.first,
              let screen = screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main else { return nil }
        return inset(frame(visible: screen.visibleFrame, desktopTop: primary.frame.maxY, percent: percentage))
    }
}

struct DrawerDrag {
    let visible: CGRect
    let startY: CGFloat
    let startHeight: CGFloat
    func height(at y:CGFloat) -> CGFloat {
        min(visible.height,max((visible.height*0.35).rounded(),(startHeight+startY-y).rounded()))
    }
    func percent(at y:CGFloat) -> Int {
        min(100,max(35,Int((height(at:y)*100/max(1,visible.height)).rounded())))
    }
    func target(at y:CGFloat,desktopTop:CGFloat) -> CGRect {
        Layout.inset(CGRect(x:visible.minX,y:desktopTop-visible.maxY,width:visible.width,height:height(at:y)))
    }
}
