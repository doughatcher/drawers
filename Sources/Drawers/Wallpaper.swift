import AppKit
import ImageIO

// One color for the current display. Only read a local wallpaper thumbnail,
// never the desktop surface, other windows, or a remote URL.
struct DrawerTint: Equatable {
    let color: NSColor
    let dark: Bool
    static let cream = DrawerTint(color:MenuPalette.cream,dark:false)
    static let graphite = DrawerTint(color:MenuPalette.rgb(0x303239),dark:true)

    static func sample(_ image:CGImage, aspect:CGFloat) -> DrawerTint? {
        guard aspect.isFinite, aspect > 0 else { return nil }
        let w = CGFloat(image.width), h = CGFloat(image.height)
        // The visible wallpaper is usually centered and scaled to fill.
        let width = min(w,h*aspect), height = min(h,w/aspect)
        let band = CGRect(x:(w-width)/2,y:(h-height)/2,width:width,height:max(1,height*0.05)).integral
        guard let strip = image.cropping(to:band),
              let space = CGColorSpace(name:CGColorSpace.sRGB),
              let context = CGContext(data:nil,width:48,height:1,bitsPerComponent:8,bytesPerRow:192,
                    space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue),
              let bytes = context.data?.assumingMemoryBound(to:UInt8.self) else { return nil }
        context.interpolationQuality = .high
        context.draw(strip,in:CGRect(x:0,y:0,width:48,height:1))
        var r:CGFloat = 0, g:CGFloat = 0, b:CGFloat = 0, alpha:CGFloat = 0
        for i in stride(from:0,to:192,by:4) {
            r += CGFloat(bytes[i])
            g += CGFloat(bytes[i+1])
            b += CGFloat(bytes[i+2])
            alpha += CGFloat(bytes[i+3])
        }
        guard alpha > 0 else { return nil }
        let lightness = (0.213*r + 0.715*g + 0.072*b)/alpha
        let dark = lightness < 0.52
        // Desaturate intense skies a little. Keep a clear contrast margin
        // for the footer labels even when the menu bar is mid-grey.
        let base: CGFloat = dark ? 0.06 : 0.985
        let weight = dark ? min(0.78,0.25/max(0.01,lightness)) : min(0.8,0.21/max(0.01,1-lightness))
        func channel(_ sum:CGFloat) -> CGFloat { base*(1-weight) + weight*sum/alpha }
        return DrawerTint(color:NSColor(srgbRed:channel(r),green:channel(g),blue:channel(b),alpha:1),dark:dark)
    }

    static func read(_ url:URL, aspect:CGFloat) -> DrawerTint? {
        guard url.isFileURL,
              let source = CGImageSourceCreateWithURL(url as CFURL,[kCGImageSourceShouldCache:false] as CFDictionary),
              let thumb = CGImageSourceCreateThumbnailAtIndex(source,CGImageSourceGetPrimaryImageIndex(source),[
                  kCGImageSourceCreateThumbnailFromImageAlways:true,
                  kCGImageSourceCreateThumbnailWithTransform:true,
                  kCGImageSourceThumbnailMaxPixelSize:160
              ] as CFDictionary) else { return nil }
        return sample(thumb,aspect:aspect)
    }
}

final class Wallpaper {
    private struct Request: Equatable {
        let url: URL?
        let aspect: CGFloat
        let dark: Bool
    }
    private var request: Request?
    private var revision = 0
    private var lastChange: Date?
    private weak var display: NSScreen?
    private var timer: Timer?
    private(set) var tint = DrawerTint.cream
    var updated: (DrawerTint) -> Void = { _ in }

    func refresh(_ screen:NSScreen, force:Bool = false) {
        let next = Request(url:NSWorkspace.shared.desktopImageURL(for:screen),
                           aspect:screen.frame.width/max(screen.frame.height,1),
                           dark:NSApp.effectiveAppearance.bestMatch(from:[.aqua,.darkAqua]) == .darkAqua)
        let unchanged = !force && request == next
        let last = lastChange
        display = screen
        request = next
        revision += 1
        let key = revision
        DispatchQueue.global(qos:.utility).async { [weak self] in
            // Rotating wallpaper can replace the same file in place.
            let changed = next.url.flatMap { url -> Date? in
                guard url.isFileURL else { return nil }
                return try? url.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate
            }
            guard !unchanged || changed != last else { return }
            let color = next.url.flatMap { DrawerTint.read($0,aspect:next.aspect) }
                       ?? (next.dark ? .graphite : .cream)
            DispatchQueue.main.async { [weak self] in
                guard let self, key == self.revision else { return }
                self.lastChange = changed
                guard color != self.tint else { return }
                self.tint = color
                self.updated(color)
            }
        }
    }

    func follow(_ window:NSWindow, on screen:NSScreen) {
        guard timer == nil || display !== screen else { return }
        if timer == nil {
            // Wallpaper rotation doesn't always issue a Space or display
            // notification. Check the URL while the drawer is visible.
            let poll = Timer(timeInterval:1.5,repeats:true) { [weak self, weak window] timer in
                guard let self, let window else { timer.invalidate(); return }
                if let screen = window.screen, window.isVisible { self.refresh(screen) }
            }
            poll.tolerance = 0.25
            RunLoop.main.add(poll,forMode:.common)
            timer = poll
        }
        refresh(screen)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }
    deinit { stop() }
}
