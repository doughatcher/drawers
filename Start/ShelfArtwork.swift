// Run from Start with swift ShelfArtwork.swift. These cards never depict live home data.
import AppKit
func color(_ hex:Int,_ alpha:CGFloat=1)->NSColor{
    NSColor(srgbRed:CGFloat(hex>>16)/255,green:CGFloat(hex>>8&255)/255,blue:CGFloat(hex&255)/255,alpha:alpha)
}
let landscape=NSImage(contentsOfFile:"Shared/Art.xcassets/Dusk.imageset/Dusk.png")!
let car=NSImage(contentsOfFile:"Shared/Art.xcassets/Tucson.imageset/Tucson.png")!
let cards=[("entrance","Front Door",0x0d2745,0x27bbb1),("tucson","Tucson",0x281f4b,0xe3975f),
           ("living","Living Room",0x162452,0x4586ea),("game","Tic-tac-toe",0x2f205f,0xaa6ae5)]
for (id,title,dark,accent) in cards {
    let context=CGContext(data:nil,width:960,height:540,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpace(name:CGColorSpace.sRGB)!,bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current=NSGraphicsContext(cgContext:context,flipped:false)
    let bounds=NSRect(x:0,y:0,width:960,height:540)
    NSGradient(starting:color(dark),ending:color(accent))!.draw(in:bounds,angle:40)
    landscape.draw(in:NSRect(x:-80,y:0,width:1120,height:560),from:.zero,operation:.sourceOver,fraction:0.25)
    NSGradient(starting:color(0x081024,0.85),ending:color(dark,0))!.draw(in:bounds,angle:90)
    let path=NSBezierPath()
    func panel(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ r:CGFloat,_ fill:NSColor){
        let p=NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r)
        fill.setFill();p.fill()
    }
    func line(_ x:CGFloat,_ y:CGFloat,_ x2:CGFloat,_ y2:CGFloat){
        path.move(to:NSPoint(x:x,y:y));path.line(to:NSPoint(x:x2,y:y2))
    }
    if id=="tucson" {
        car.draw(in:NSRect(x:155,y:170,width:650,height:238))
    } else if id=="entrance" {
        line(345,191,345,334);line(345,334,480,442);line(480,442,615,334)
        line(615,334,615,191);line(345,191,615,191)
        panel(430,191,100,137,15,color(0xffeac4))
        panel(498,249,17,17,8.5,color(0x163840))
    } else if id=="living" {
        path.appendRoundedRect(NSRect(x:296,y:230,width:368,height:206),xRadius:24,yRadius:24)
        line(421,187,539,187)
        panel(319,252,322,162,10,color(0xffffff,0.15))
        let arrow=NSBezierPath()
        arrow.move(to:NSPoint(x:454,y:282));arrow.line(to:NSPoint(x:532,y:333))
        arrow.line(to:NSPoint(x:454,y:384));arrow.close()
        color(0xffe0bb).setFill();arrow.fill()
    } else {
        for i:CGFloat in [-1,1] {
            line(480+44*i,186,480+44*i,443);line(352,315+44*i,608,315+44*i)
        }
        for (x,y) in [(392.0,403.0),(480.0,315.0),(568.0,227.0)]{
            line(x-18,y-18,x+18,y+18);line(x+18,y-18,x-18,y+18)
        }
        for (x,y) in [(480.0,403.0),(392.0,227.0),(568.0,315.0)]{
            let circle=NSBezierPath(ovalIn:NSRect(x:x-20,y:y-20,width:40,height:40))
            circle.lineWidth=11;color(0xffc383).setStroke();circle.stroke()
        }
    }
    path.lineWidth=id=="game" ? 10:16
    path.lineCapStyle = .round;path.lineJoinStyle = .round
    NSColor.white.setStroke();path.stroke()
    let attrs:[NSAttributedString.Key:Any]=[.font:NSFont.systemFont(ofSize:61,weight:.semibold),.foregroundColor:NSColor.white]
    let text=title as NSString
    text.draw(at:NSPoint(x:480-text.size(withAttributes:attrs).width/2,y:63),withAttributes:attrs)
    NSGraphicsContext.restoreGraphicsState()
    let png=NSBitmapImageRep(cgImage:context.makeImage()!)
    try png.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"TopShelf/\(id).png"))
}
