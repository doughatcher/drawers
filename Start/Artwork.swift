// Run with swift Artwork.swift from this directory when Drawers artwork changes.
import AppKit

let fm = FileManager.default
func directory(_ path:String, _ metadata:[String:Any] = [:]) throws {
    try fm.createDirectory(atPath:path, withIntermediateDirectories:true)
    var object = metadata
    object["info"] = ["author":"xcode","version":1] as [String:Any]
    try JSONSerialization.data(withJSONObject:object, options:[.prettyPrinted,.sortedKeys])
        .write(to:URL(fileURLWithPath:path+"/Contents.json"))
}
func png(_ path:String, _ w:Int, _ h:Int, alpha:Bool = true, draw:(NSRect)->Void) throws {
    let format: CGImageAlphaInfo = alpha ? .premultipliedLast : .noneSkipLast
    let context = CGContext(data:nil, width:w, height:h, bitsPerComponent:8, bytesPerRow:0,
                            space:CGColorSpace(name:CGColorSpace.sRGB)!, bitmapInfo:format.rawValue)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext:context, flipped:false)
    draw(NSRect(x:0,y:0,width:w,height:h))
    NSGraphicsContext.restoreGraphicsState()
    let bitmap = NSBitmapImageRep(cgImage:context.makeImage()!)
    try bitmap.representation(using:.png, properties:[:])!.write(to:URL(fileURLWithPath:path))
}
func gradient(_ path:NSBezierPath,_ top:Int,_ bottom:Int) {
    func color(_ rgb:Int) -> NSColor {
        NSColor(srgbRed:CGFloat(rgb>>16)/255,green:CGFloat(rgb>>8 & 255)/255,blue:CGFloat(rgb & 255)/255,alpha:1)
    }
    NSGradient(starting:color(bottom),ending:color(top))!.draw(in:path,angle:90)
}
func glyph(_ r:NSRect, background:Bool, foreground:Bool) {
    if background { gradient(NSBezierPath(rect:r),0x2d4166,0x0a1126) }
    if foreground {
        let size = r.height/1024
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.translateBy(x:r.midX - r.height/2,y:0)
        ctx.scaleBy(x:size,y:size)
        func pane(_ x:CGFloat,_ y:CGFloat,_ w:CGFloat,_ h:CGFloat,_ radius:CGFloat,_ top:Int,_ bottom:Int) {
            gradient(NSBezierPath(roundedRect:.init(x:x,y:y,width:w,height:h),xRadius:radius,yRadius:radius),top,bottom)
        }
        pane(162,530,700,273,74,0x97efff,0x379dff)
        pane(162,221,700,270,74,0x418af5,0x493ccb)
        pane(396,348,232,43,21,0xddeaff,0xc6dcff)
        let p = NSBezierPath()
        p.move(to:.init(x:427,y:702)); p.line(to:.init(x:512,y:626)); p.line(to:.init(x:597,y:702))
        p.lineWidth=51; p.lineJoinStyle = .round; p.lineCapStyle = .round
        NSColor(srgbRed:0.072,green:0.14,blue:0.31,alpha:1).setStroke(); p.stroke()
    }
}
let art = "Shared/Art.xcassets"
try directory(art)
for (name,svg,w,h) in [("Tucson","../Resources/Tucson-Hampton-Grey.svg",1230,450),("Dusk","../docs/assets/dusk.svg",2400,1200)] {
    let folder = art + "/" + name + ".imageset"
    try directory(folder,["images":[["filename":name+".png","idiom":"universal","scale":"1x"]]])
    let image = NSImage(contentsOfFile:svg)!
    try png(folder+"/"+name+".png",w,h,alpha:name=="Tucson"){ image.draw(in:$0) }
}
for (name,idiom,platform,path) in [("AppIcon","universal","ios","Phone"),("WatchIcon","universal","watchos","Watch")] {
    let catalog = path+"/Icons.xcassets"
    try directory(catalog)
    let folder = catalog+"/"+name+".appiconset"
    try directory(folder,["images":[["filename":"Icon.png","idiom":idiom,"platform":platform,"size":"1024x1024"]]])
    try png(folder+"/Icon.png",1024,1024,alpha:false){ glyph($0,background:true,foreground:true) }
}
let catalog = "TV/Icons.xcassets"
try directory(catalog)
let tv = catalog+"/TVIcon.brandassets"
var assets = [[String:String]]()
for (name,role,w,h) in [("Icon","primary-app-icon",400,240),("Store","primary-app-icon",1280,768),("Shelf","top-shelf-image",1920,720),("Wide","top-shelf-image-wide",2320,720)] {
    let layered = role == "primary-app-icon"
    let file = name + (layered ? ".imagestack":".imageset")
    let dir = tv+"/"+file
    assets.append(["filename":file,"idiom":"tv","role":role,"size":"\(w)x\(h)"])
    let layers = ["Symbol.imagestacklayer","Base.imagestacklayer"]
    if layered { try directory(dir,["layers": layers.map{ ["filename":$0] }]) }
    for layer in (layered ? layers : [""]) {
        let subfolder = layered ? dir+"/"+layer+"/Content.imageset" : dir
        if layered {try directory(dir+"/"+layer)}
        let scales = name == "Store" ? [1] : [1,2]
        try directory(subfolder,["images":scales.map{ ["filename":"\($0).png","idiom":"tv","scale":"\($0)x"] }])
        for scale in scales {
            try png(subfolder+"/\(scale).png",w*scale,h*scale,alpha:layer==layers[0]) { r in
                if !layered { NSImage(contentsOfFile:"../docs/assets/dusk.svg")!.draw(in:r) }
                else { glyph(r,background:layer==layers[1],foreground:layer==layers[0]) }
            }
        }
    }
}
try directory(tv,["assets":assets])
