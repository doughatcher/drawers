import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for base in [16,32,128,256,512] {
    for scale in [1,2] {
        let size = base * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes:nil, pixelsWide:size, pixelsHigh:size, bitsPerSample:8,
            samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
        NSGraphicsContext.saveGraphicsState()
        let ctx = NSGraphicsContext(bitmapImageRep:rep)!
        NSGraphicsContext.current = ctx
        let k = CGFloat(size)/1024
        ctx.cgContext.scaleBy(x:k,y:k)
        func color(_ rgb: Int) -> NSColor {
            NSColor(srgbRed: CGFloat((rgb>>16)&255)/255,green:CGFloat((rgb>>8)&255)/255,blue:CGFloat(rgb&255)/255,alpha:1)
        }
        func pill(_ x:Int,_ y:Int,_ w:Int,_ h:Int,_ r:CGFloat,_ light:Int,_ dark:Int) {
            let path = NSBezierPath(roundedRect:NSRect(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r)
            NSGradient(starting:color(dark),ending:color(light))!.draw(in:path,angle:90)
        }
        pill(92,92,840,840,196,0x273755,0x101729)
        pill(202,521,620,240,64,0x8eeaff,0x3da2ff)
        pill(202,263,620,225,64,0x4082ef,0x4744c2)
        pill(409,395,206,38,19,0xddeaff,0xc6dcff)
        let path = NSBezierPath()
        path.move(to:NSPoint(x:435,y:675))
        path.line(to:NSPoint(x:512,y:608))
        path.line(to:NSPoint(x:589,y:675))
        path.lineWidth = 43
        path.lineJoinStyle = .round
        path.lineCapStyle = .round
        color(0x102452).setStroke()
        path.stroke()
        ctx.flushGraphics()
        NSGraphicsContext.restoreGraphicsState()
        let file = "icon_\(base)x\(base)" + (scale == 2 ? "@2x" : "") + ".png"
        try rep.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(file))
    }
}
