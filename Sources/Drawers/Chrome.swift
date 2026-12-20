import AppKit
import QuartzCore

private final class DrawerPanel: NSPanel {
    // The border can extend behind the bottom of the menu bar. AppKit's
    // default constraint would shift the entire content down a point.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
    var hostedTab: DrawerTab?
    var hostsShell: Bool { hostedTab == .terminal }
    override var canBecomeKey: Bool { hostedTab != nil }
    var lostFocus: () -> Void = {}
    var changeFocus: (NSResponder?) -> Void = {_ in}
    var command: (ShellAction) -> Void = {_ in}
    @discardableResult override func makeFirstResponder(_ responder:NSResponder?) -> Bool {
        let accepted = super.makeFirstResponder(responder)
        if accepted && hostsShell { changeFocus(firstResponder) }
        return accepted
    }
    // This accessory app has no Edit menu. Route commands to the visible editor.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if hostsShell, let action = ShellAction.shortcut(event) {
            if !event.isARepeat { command(action) }
            return true
        }
        if hostsShell, event.modifierFlags.intersection([.command,.control,.option,.shift]) == .command,
           let key = event.charactersIgnoringModifiers,
           let command = ["c":"copy:", "v":"paste:", "a":"selectAll:", "f":"findInPane:", "k":"clearHistory:"][key],
           firstResponder?.tryToPerform(NSSelectorFromString(command),with:self) == true { return true }
        if hostedTab == .shortcuts, event.modifierFlags.intersection([.command,.control,.option,.shift]) == .command,
           let key = event.charactersIgnoringModifiers,
           let edit = ["c":"copy:", "x":"cut:", "v":"paste:", "a":"selectAll:"][key],
           firstResponder?.tryToPerform(NSSelectorFromString(edit),with:self) == true { return true }
        return super.performKeyEquivalent(with:event)
    }
    override func resignKey() {
        super.resignKey()
        if hostedTab != nil { lostFocus() }
    }
}

private func floatingPanel(clicks:Bool = false) -> DrawerPanel {
    let p = DrawerPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    p.animationBehavior = .none
    p.level = .floating
    p.isOpaque = false
    p.backgroundColor = .clear
    p.hasShadow = false
    p.hidesOnDeactivate = false
    p.ignoresMouseEvents = !clicks
    p.isReleasedWhenClosed = false
    p.collectionBehavior = [.transient,.ignoresCycle,.moveToActiveSpace]
    return p
}

private func glass() -> NSVisualEffectView {
    let view = NSVisualEffectView()
    view.appearance = NSAppearance(named:.aqua)
    view.material = .menu
    view.blendingMode = .behindWindow
    view.state = .active
    view.wantsLayer = true
    return view
}

// Warm defaults until the active display's wallpaper tint is available.
enum MenuPalette {
    static func rgb(_ hex: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(hex >> 16 & 255)/255,
                green: CGFloat(hex >> 8 & 255)/255,
                blue: CGFloat(hex & 255)/255, alpha:1)
    }
    static let cream = rgb(0xE9E2CF)
    static let activeInk = rgb(0x211F19)
    static let idleInk = rgb(0x302F2B)
    static let selectedFill = rgb(0xFFFAEB)
    static let tintOpacity: CGFloat = 0.39
    static let skyOpacity: CGFloat = 0.52
    static let footerOpacity: CGFloat = 0.31
    static let bottomRadius: CGFloat = 21
}

// An independent, passive surface lets the glass span the entire menu bar
// even when the terminal accepts clicks or the drawer has wide side margins.
// Only one panel exists during the transition between the still and live app.
final class MenuFrost {
    private let panel = floatingPanel()
    private let material = glass()
    private let wash = NSView()
    let sampler = MenuSampler()
    private var live: CGRect?
    private var moving: CGRect?
    private var tint = DrawerTint.cream
    var aligned: Bool {
        guard let live else { return true }
        return panel.isVisible && panel.isOnActiveSpace && panel.frame == live
    }
    init() {
        panel.isExcludedFromWindowsMenu = true
        material.material = .hudWindow
        wash.wantsLayer = true
        wash.autoresizingMask = [.width,.height]
        material.addSubview(wash)
        panel.contentView = material
        wash.frame = material.bounds
        apply(.cream)
    }
    func apply(_ next:DrawerTint) {
        tint = next
        material.appearance = NSAppearance(named:next.dark ? .darkAqua : .aqua)
        let alpha = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? 1 : MenuPalette.skyOpacity
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        wash.layer?.backgroundColor = tint.color.withAlphaComponent(alpha).cgColor
        CATransaction.commit()
    }
    func update(_ rect:CGRect?, transition:Bool = false) {
        if transition { moving = rect } else { live = rect }
        sampler.follow(live ?? moving)
        guard let band = live ?? moving else {
            if panel.isVisible { panel.orderOut(nil) }
            return
        }
        if panel.isVisible && !panel.isOnActiveSpace { panel.orderOut(nil) }
        if panel.frame != band { panel.setFrame(band,display:true) }
        if !panel.isVisible { panel.orderFrontRegardless() }
    }
}

// One continuous, click-through frame with a transparent center. The separate
// tab controls sit over its bottom band and do not cover any app content.
final class CreamRim: NSView {
    var edge: MenuEdge? { didSet { needsDisplay = true } }
    var tint = DrawerTint.cream { didSet { needsDisplay = true } }
    var opening: CGRect = .zero { didSet { needsDisplay = true } }
    override var isOpaque: Bool { false }
    static func path(bounds: CGRect, opening: CGRect) -> NSBezierPath {
        let corner = min(MenuPalette.bottomRadius,bounds.height/2,bounds.width/2)
        let rim = NSBezierPath()
        rim.move(to:CGPoint(x:bounds.minX,y:bounds.maxY))
        rim.line(to:CGPoint(x:bounds.minX,y:bounds.minY+corner))
        rim.appendArc(withCenter:CGPoint(x:bounds.minX+corner,y:bounds.minY+corner),
                      radius:corner,startAngle:180,endAngle:270)
        rim.line(to:CGPoint(x:bounds.maxX-corner,y:bounds.minY))
        rim.appendArc(withCenter:CGPoint(x:bounds.maxX-corner,y:bounds.minY+corner),
                      radius:corner,startAngle:270,endAngle:360)
        rim.line(to:CGPoint(x:bounds.maxX,y:bounds.maxY))
        rim.close()
        rim.windingRule = .evenOdd
        rim.append(NSBezierPath(roundedRect:opening,xRadius:15,yRadius:15))
        return rim
    }

    // The mask sets coverage of the backdrop blur. Fading it would mix
    // sharp desktop pixels back into the footer. Fade only the tint below.
    func materialMask() -> NSImage {
        let cutout = opening
        return NSImage(size:bounds.size,flipped:false) { rect in
            NSColor.white.setFill()
            CreamRim.path(bounds:rect,opening:cutout).fill()
            return true
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill(using:.copy)
        NSGraphicsContext.saveGraphicsState()
        Self.path(bounds:bounds,opening:opening).addClip()
        let alpha = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? 1 : MenuPalette.tintOpacity
        let lower = alpha == 1 ? 1 : MenuPalette.footerOpacity
        let color = tint.color
        NSGradient(starting:color.withAlphaComponent(lower),ending:color.withAlphaComponent(alpha))?
            .draw(from:CGPoint(x:0,y:opening.minY-6),to:CGPoint(x:0,y:opening.minY+65),
                  options:[.drawsBeforeStartingLocation,.drawsAfterEndingLocation])
        // Blend the last few points up into the warmer menu bar. The same
        // full-strength blur remains underneath, including around the footer.
        if alpha < 1 {
            let top = (MenuPalette.skyOpacity-alpha)/(1-alpha)
            NSGradient(starting:color.withAlphaComponent(0),ending:color.withAlphaComponent(top))?
                .draw(from:CGPoint(x:0,y:bounds.maxY-52),to:CGPoint(x:0,y:bounds.maxY-5),
                      options:[.drawsAfterEndingLocation])
            if let edge, let frame = window?.frame, abs(frame.maxY-edge.band.minY) <= 1 {
                edge.draw(in:bounds,screenX:frame.minX)
            }
        }
        NSGraphicsContext.restoreGraphicsState()
    }
}

private final class BottomShadow: NSView {
    override func draw(_ dirtyRect:NSRect) {
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 13
        shadow.shadowOffset = NSSize(width:0,height:-5)
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.21)
        let path = NSBezierPath(roundedRect:CGRect(x:3,y:21,width:bounds.width-6,height:64),xRadius:20,yRadius:20)
        let clip = NSBezierPath(rect:bounds)
        clip.append(path)
        clip.windingRule = .evenOdd
        clip.addClip()
        shadow.set()
        NSColor.black.setFill()
        path.fill()
    }
}

private final class ControlCover: NSView {
    var reveal: () -> Void = {}
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach { removeTrackingArea($0) }
        addTrackingArea(NSTrackingArea(rect:bounds,options:[.activeAlways,.mouseEnteredAndExited,.inVisibleRect],owner:self,userInfo:nil))
    }
    override func mouseEntered(with event:NSEvent) { reveal() }
    override func mouseDown(with event:NSEvent) { reveal() }
}

final class DrawerChrome: NSObject {
    private let framePanel = floatingPanel()
    let menuFrost = MenuFrost()
    private let wallpaper = Wallpaper()
    func followMenu(_ button:NSStatusBarButton) {
        wallpaper.observe(button)
        refreshWallpaper()
    }
    var tint: DrawerTint { wallpaper.tint }
    func refreshWallpaper() {
        if let screen = (attached ? framePanel.screen : nil) ?? NSScreen.main {
            wallpaper.refresh(screen,force:true)
        }
    }
    private func apply(_ tint:DrawerTint) {
        menuFrost.sampler.refresh()
        rim.tint = tint
        menuFrost.apply(tint)
        strip.apply(tint)
        frost.appearance = NSAppearance(named:tint.dark ? .darkAqua : .aqua)
    }
    private let handles = [floatingPanel(clicks:true),floatingPanel(clicks:true)]
    var dragSide: (SideDrag,CGFloat,Bool) -> Void = {_,_,_ in}
    private let shade = floatingPanel()
    private let rim = CreamRim()
    var dragHeight: (DrawerDrag,CGFloat,Bool) -> Void = {_,_,_ in}
    private var focusToken = 0
    private var handoffUntil: TimeInterval = 0
    private weak var contentResponder: NSView?
    private let frost = glass()
    private let host = NSView()
    private let strip = DrawerStrip(frame:.zero)
    private var slideGeneration = 0
    var shellCommand: (ShellAction) -> Void = {_ in}
    var focusChanged: (NSResponder?) -> Void = {_ in}
    var canDismiss: () -> Bool = { true }
    func updateShell(_ state:ShellSummary, expand:Bool) { strip.update(state,expand:expand) }
    private var hostedView: NSView?
    var hasContent: Bool { hostedView != nil }
    var hasTerminal: Bool { framePanel.hostsShell }
    var contentIsKey: Bool { hasContent && framePanel.isKeyWindow }
    var lostFocus: () -> Void = {}
    private var animate: Bool { Motion.enabled }
    private let footer = floatingPanel(clicks:true)
    private let cover = floatingPanel(clicks:true)
    private var hover: Timer?
    private var attached = false
    private var coversControls = false

    // The AX window belongs to another process. Group our own panels so
    // AppKit moves them together, and check membership even at equal bounds.
    private var externalParts: [DrawerPanel] {
        [shade] + handles + (strip.isHidden ? [] : [footer])
    }
    var externalFrameVisible: Bool {
        guard attached, !hasContent, menuFrost.aligned else { return false }
        let parts = [framePanel] + externalParts + (coversControls && hover?.isValid != true ? [cover] : [])
        return parts.allSatisfy { $0.isVisible && $0.isOnActiveSpace }
    }
    private func ungroup() {
        for child in framePanel.childWindows ?? [] { framePanel.removeChildWindow(child) }
    }
    private func group() {
        if strip.isHidden && footer.parent === framePanel { framePanel.removeChildWindow(footer) }
        for part in externalParts where part.parent !== framePanel {
            framePanel.addChildWindow(part,ordered:part === shade ? .below : .above)
        }
    }

    var primary = "Codex"
    private(set) var selected = DrawerTab.primary
    var showsShortcuts = false {
        didSet {
            if attached { strip.show(primary:primary,tab:selected,showsShortcuts:showsShortcuts,animated:false) }
        }
    }
    var switchTo: (Int) -> Void = {_ in}

    override init() {
        super.init()
        host.wantsLayer = true
        let viewport = NSView()
        viewport.wantsLayer = true
        viewport.layer?.masksToBounds = true
        host.autoresizingMask = [.width,.height]
        viewport.addSubview(host)
        framePanel.contentView = viewport
        framePanel.changeFocus = { [weak self] in self?.focusChanged($0) }
        framePanel.command = { [weak self] in self?.shellCommand($0) }
        framePanel.lostFocus = { [weak self] in self?.checkFocus() }
        strip.dragHeight = { [weak self] drag,y,end in self?.dragHeight(drag,y,end) }
        for (index,panel) in handles.enumerated() {
            let grip = SideHandle()
            grip.left = index == 0
            grip.toolTip = "Drag to adjust both margins. Double-click for full width."
            grip.resize = { [weak self] in self?.dragSide($0,$1,$2) }
            panel.backgroundColor = NSColor.black.withAlphaComponent(0.002)
            panel.contentView = grip
        }
        shade.contentView = BottomShadow()
        frost.material = .hudWindow
        frost.appearance = NSAppearance(named:.darkAqua)
        rim.wantsLayer = true
        for v in [frost,rim] {
            v.frame = host.bounds
            v.autoresizingMask = [.width,.height]
            host.addSubview(v)
        }
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(accessibilityChanged),
            name:NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,object:nil)
        footer.appearance = NSAppearance(named:.aqua)
        strip.appearance = NSAppearance(named:.aqua)
        strip.switchTo = { [weak self] in self?.switchTo($0) }
        strip.command = { [weak self] in self?.shellCommand($0) }
        footer.contentView = NSView()
        let target = ControlCover()
        target.wantsLayer = true
        target.layer?.cornerRadius = 7
        target.layer?.masksToBounds = true
        // A solid system color conceals the controls without leaking their colors through a blur.
        target.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
        target.reveal = { [weak self] in self?.uncover() }
        cover.contentView = target
        menuFrost.sampler.changed = { [weak self] in self?.rim.edge = $0 }
        wallpaper.updated = { [weak self] tint in self?.apply(tint) }
        apply(wallpaper.tint)
        refreshWallpaper()
        cover.level = NSWindow.Level(rawValue:NSWindow.Level.floating.rawValue+1)
    }
    func visibleCover(in frame:CGRect) -> CGRect? {
        guard coversControls, cover.isVisible, cover.isOnActiveSpace, let top = NSScreen.screens.first?.frame.maxY else { return nil }
        let window = Layout.cocoa(frame,top:top)
        return cover.frame.offsetBy(dx:-window.minX,dy:-window.minY)
    }
    private func uncover() {
        cover.orderOut(nil)
        hover?.invalidate()
        hover = Timer.scheduledTimer(withTimeInterval:0.12,repeats:true) { [weak self] timer in
            guard let self, self.attached else { timer.invalidate(); return }
            if !self.cover.frame.insetBy(dx:-18,dy:-12).contains(NSEvent.mouseLocation) {
                timer.invalidate()
                self.cover.orderFrontRegardless()
            }
        }
    }
    @objc private func accessibilityChanged() {
        menuFrost.apply(tint)
        rim.needsDisplay = true
    }

    // Hiding the previous AX application can activate Finder just after
    // making a nonactivating panel key. Only recover during this handoff.
    private func checkFocus() {
        let token = focusToken
        let transferring = ProcessInfo.processInfo.systemUptime < handoffUntil
        DispatchQueue.main.asyncAfter(deadline:.now() + (transferring ? 0.075 : 0.025)) { [weak self] in
            guard let self, token == self.focusToken, self.hasContent, !self.contentIsKey else { return }
            // Finder becomes active as soon as a drag starts. Let a drop
            // restore focus, or dismiss normally when the button is released.
            if NSEvent.pressedMouseButtons & 1 != 0 { self.checkFocus(); return }
            if transferring, self.canDismiss(), let responder = self.contentResponder, responder.window === self.framePanel {
                self.handoffUntil = 0
                self.framePanel.makeKeyAndOrderFront(nil)
                self.framePanel.makeFirstResponder(responder)
            } else { self.lostFocus() }
        }
    }

    private func detachContent(keepPanel:Bool = false) {
        focusToken += 1
        handoffUntil = 0
        contentResponder = nil
        framePanel.hostedTab = nil
        framePanel.ignoresMouseEvents = true
        if hostedView != nil {
            framePanel.makeFirstResponder(nil)
            hostedView?.removeFromSuperview()
            hostedView = nil
            if !keepPanel && framePanel.isKeyWindow { framePanel.orderOut(nil) }
        }
    }

    func hide() {
        menuFrost.update(nil)
        wallpaper.stop()
        cancelSlide()
        detachContent()
        ungroup()
        attached = false
        coversControls = false
        hover?.invalidate()
        for p in [framePanel,footer,cover,shade] + handles { p.orderOut(nil) }
    }
    func show(_ frame:CGRect, controls:CGRect?, content:NSView? = nil, focus:NSView? = nil, tab:DrawerTab = .terminal) {
        guard let desktop = NSScreen.screens.first else { return }
        let r = Layout.cocoa(frame,top:desktop.frame.maxY)
        guard let display = NSScreen.screens.first(where:{$0.frame.contains(CGPoint(x:r.midX,y:r.midY))}) else { return }
        let outer = Layout.outer(r).intersection(display.visibleFrame)
        guard !outer.isNull else { return }
        // Re-ordering an already visible panel need not move it to the
        // destination Space. Withdraw the whole group before reattaching.
        if attached && !hasContent {
            if !externalFrameVisible { hide() }
            else if content != nil { ungroup() }
        }
        wallpaper.follow(framePanel,on:display)
        let next:DrawerTab = content == nil ? .primary : tab
        let switching = attached && selected != next
        let flow = switching && animate
        selected = next
        attached = true
        // Adjacent edges avoid a strip of double blur at Retina scale.
        menuFrost.update(Layout.menuBand(outer:outer,screen:display.frame,visible:display.visibleFrame))
        if hostedView !== content { detachContent(keepPanel:content != nil) }
        let updateMask = outer.size != framePanel.frame.size || frost.maskImage == nil
        framePanel.setFrame(outer,display:false)
        let opening = r.offsetBy(dx:-framePanel.frame.minX,dy:-framePanel.frame.minY)
        if updateMask || opening != rim.opening {
            rim.opening = opening
            frost.maskImage = rim.materialMask()
        }
        if let content {
            content.frame = opening
            if hostedView == nil {
                host.addSubview(content)
                hostedView = content
            }
            framePanel.hostedTab = next
            framePanel.ignoresMouseEvents = false
            if let focus {
                focusToken += 1
                contentResponder = focus
                handoffUntil = switching ? ProcessInfo.processInfo.systemUptime+0.38 : 0
                framePanel.makeKeyAndOrderFront(nil)
                framePanel.makeFirstResponder(focus)
            }
        }
        framePanel.orderFrontRegardless()
        shade.setFrame(CGRect(x:outer.minX,y:outer.minY-21,width:outer.width,height:42),display:true)
        shade.order(.below,relativeTo:framePanel.windowNumber)
        let bar = CGRect(x:outer.minX,y:outer.minY,width:outer.width,height:max(0,r.minY-outer.minY))
        strip.frame = CGRect(origin:.zero,size:bar.size)
        strip.isHidden = bar.height < 30
        if content != nil {
            // Let the terminal, tabs and frosted frame move as one surface.
            footer.orderOut(nil)
            if strip.superview !== host { host.addSubview(strip) }
        } else if !strip.isHidden {
            footer.setFrame(bar,display:false)
            if strip.superview !== footer.contentView { footer.contentView?.addSubview(strip) }
            footer.orderFrontRegardless()
        } else { footer.orderOut(nil) }
        for panel in handles {
            guard let grip = panel.contentView as? SideHandle else { continue }
            grip.outer = outer
            let x = grip.left ? outer.minX : outer.maxX-Layout.side
            panel.setFrame(CGRect(x:x,y:r.minY,width:Layout.side,height:r.height),display:false)
            panel.orderFrontRegardless()
        }
        if content == nil { group() }
        strip.show(primary:primary,tab:next,showsShortcuts:showsShortcuts,animated:flow)
        if flow { dissolve(in:opening) }
        coversControls = false
        if let controls, frame.contains(controls) {
            coversControls = true
            let area = Layout.cocoa(controls.insetBy(dx:-4,dy:-4),top:desktop.frame.maxY)
            cover.contentView?.layer?.backgroundColor = NSColor.windowBackgroundColor.cgColor
            cover.setFrame(area,display:true)
            if area.contains(NSEvent.mouseLocation) { uncover() } else { cover.orderFrontRegardless() }
        } else {
            hover?.invalidate()
            cover.orderOut(nil)
        }
    }

    func cancelSlide() {
        slideGeneration += 1
        host.layer?.removeAnimation(forKey:"terminalSlide")
    }

    func slideContent(opening:Bool, completion:@escaping () -> Void) {
        guard animate, let layer = host.layer else { cancelSlide(); completion(); return }
        shade.orderOut(nil)
        let distance = host.bounds.height * (host.isFlipped ? -1 : 1)
        let from = layer.animation(forKey:"terminalSlide") == nil
            ? (opening ? distance : 0) : (layer.presentation()?.transform.m42 ?? 0)
        let to = opening ? 0 : distance
        cancelSlide()
        let token = slideGeneration
        let motion = CABasicAnimation(keyPath:"transform.translation.y")
        motion.fromValue = from
        motion.toValue = to
        motion.duration = Motion.duration(opening:opening) * max(0.4,abs(to-from)/max(1,abs(distance)))
        motion.timingFunction = opening ? Motion.settle : Motion.leave
        motion.fillMode = .both
        motion.isRemovedOnCompletion = opening
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, self.slideGeneration == token else { return }
            if opening { self.shade.order(.below,relativeTo:self.framePanel.windowNumber) }
            completion()
        }
        layer.add(motion,forKey:"terminalSlide")
        CATransaction.commit()
    }

    private func dissolve(in rect: CGRect) {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency else { return }
        let wash = glass()
        wash.appearance = NSAppearance(named:.darkAqua)
        wash.material = .hudWindow
        wash.frame = rect
        wash.layer?.cornerRadius = 15
        wash.layer?.masksToBounds = true
        wash.alphaValue = 0.34
        host.addSubview(wash)
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.17
            context.timingFunction = CAMediaTimingFunction(name:.easeOut)
            wash.animator().alphaValue = 0
        } completionHandler: { wash.removeFromSuperview() }
    }

}

// Animate the rim, tabs and optional Codex still together over inert glass.
// The live window stays at its final size and retains keyboard and mouse input.
final class Reveal {
    private let menuFrost: MenuFrost?
    private let panel = floatingPanel()
    private let root = NSView()
    private let clip = CALayer()
    private let trim = CreamRim()
    private let picture = CALayer()
    private let cover = CALayer()
    var showingImage: Bool { picture.contents != nil }
    func discardImage() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        picture.contents = nil
        picture.isHidden = true
        CATransaction.commit()
    }
    private let tabs = DrawerStrip(frame:.zero)
    private var sequence = 0
    private var step = 0
    private var finish: (() -> Void)?
    var waitingForPair: Bool { finish != nil }
    func paired() {
        let action = finish
        finish = nil
        action?()
    }
    init(menuFrost:MenuFrost? = nil) {
        self.menuFrost = menuFrost
        root.wantsLayer = true
        let background = glass()
        background.appearance = NSAppearance(named:.darkAqua)
        background.material = .hudWindow
        background.frame = root.bounds
        background.autoresizingMask = [.width,.height]
        root.addSubview(background)
        // Move the same rim and tab layout as the live drawer. The material
        // underneath stays still, avoiding repeated backdrop sampling.
        trim.wantsLayer = true
        picture.cornerRadius = 15
        picture.cornerCurve = .continuous
        picture.masksToBounds = true
        picture.isHidden = true
        cover.cornerRadius = 7
        picture.addSublayer(cover)
        trim.layer?.addSublayer(picture)
        tabs.appearance = NSAppearance(named:.aqua)
        tabs.setAccessibilityHidden(true)
        trim.addSubview(tabs)
        root.addSubview(trim)
        panel.contentView = root
        panel.level = NSWindow.Level(rawValue:NSWindow.Level.floating.rawValue+3)
        clip.backgroundColor = NSColor.black.cgColor
        clip.cornerRadius = MenuPalette.bottomRadius
        clip.maskedCorners = [.layerMinXMinYCorner,.layerMaxXMinYCorner]
        root.layer?.mask = clip
    }
    func cancel() {
        sequence += 1
        menuFrost?.update(nil,transition:true)
        finish = nil
        discardImage()
        panel.orderOut(nil)
        clip.removeAllAnimations()
        trim.layer?.removeAnimation(forKey:"reveal")
        root.layer?.removeAllAnimations()
    }
    func run(frame:CGRect,opening:Bool,primary:String,showsShortcuts:Bool = false,image:SlideImage? = nil,tint:DrawerTint = .cream,swap:@escaping () -> Void) {
        cancel()
        guard let top = NSScreen.screens.first?.frame.maxY else { swap(); return }
        let r = Layout.outer(Layout.cocoa(frame,top:top))
        if let display = Layout.screen(for:frame) {
            menuFrost?.update(Layout.menuBand(outer:r,screen:display.frame,visible:display.visibleFrame),transition:true)
        }
        panel.setFrame(r,display:false)
        trim.edge = menuFrost?.sampler.edge
        trim.tint = tint
        tabs.apply(tint)
        trim.frame = root.bounds
        trim.opening = CGRect(x:Layout.side,y:Layout.tabBar,width:frame.width,height:frame.height)
        tabs.frame = CGRect(x:0,y:0,width:r.width,height:Layout.tabBar)
        tabs.show(primary:primary,tab:.primary,showsShortcuts:showsShortcuts,animated:false)
        let key = sequence
        let slide: Double = image != nil ? Motion.duration(opening:opening) : (opening ? 0.145 : 0.15)
        let fade: Double = image != nil ? 0.04 : (opening ? 0.065 : 0.05)
        // Never assign frame while a previous transform is active. A second
        // opening otherwise starts with the mask displaced by a full height.
        let offset = r.height * (root.isFlipped ? -1 : 1)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if let image {
            picture.frame = trim.opening
            picture.contents = image.bitmap
            picture.isHidden = false
            cover.isHidden = image.cover == nil
            cover.frame = image.cover ?? .zero
            cover.backgroundColor = NSColor.windowBackgroundColor.cgColor
        }
        clip.transform = CATransform3DIdentity
        clip.bounds = CGRect(origin:.zero,size:r.size)
        clip.position = CGPoint(x:r.width/2,y:r.height/2)
        clip.opacity = opening || image != nil ? 1 : 0
        clip.transform = opening ? CATransform3DMakeTranslation(0,offset,0) : CATransform3DIdentity
        CATransaction.commit()
        panel.orderFrontRegardless()
        panel.displayIfNeeded()
        func phase(_ moving:Bool, then:@escaping () -> Void) {
            // A panel taken off its Space can stop getting compositor
            // completions. Bound each phase and consume it exactly once.
            step += 1
            let expected = step
            let duration = moving ? slide : fade
            let advance = { [weak self] in
                guard let self, self.sequence == key, self.step == expected else { return }
                self.step += 1
                then()
            }
            CATransaction.begin()
            CATransaction.setCompletionBlock(advance)
            CATransaction.setDisableActions(true)
            let animation = CABasicAnimation(keyPath:moving ? "transform.translation.y" : "opacity")
            animation.duration = duration
            let hz = Float(max(1,panel.screen?.maximumFramesPerSecond ?? 60))
            animation.preferredFrameRateRange = CAFrameRateRange(minimum:min(hz,60),maximum:hz,preferred:hz)
            animation.timingFunction = moving ? (opening ? Motion.settle : Motion.leave) : CAMediaTimingFunction(name:.easeInEaseOut)
            if moving {
                animation.fromValue = opening ? offset : 0
                animation.toValue = opening ? 0 : offset
                clip.transform = opening ? CATransform3DIdentity : CATransform3DMakeTranslation(0,offset,0)
                clip.add(animation,forKey:"reveal")
                trim.layer?.add(animation,forKey:"reveal")
            } else {
                animation.fromValue = opening ? 1 : 0
                animation.toValue = opening ? 0 : 1
                clip.opacity = opening ? 0 : 1
                clip.add(animation,forKey:"fade")
            }
            CATransaction.commit()
            CATransaction.flush()
            DispatchQueue.main.asyncAfter(deadline:.now()+duration+1/Double(hz),execute:advance)
        }
        if !opening && image != nil {
            // The still already matches the live content. Commit it before
            // hiding the app, then slide immediately without a second fade.
            CATransaction.flush()
            swap()
            guard sequence == key else { return }
            phase(true) { [weak self] in self?.cancel() }
            return
        }
        if !opening {
            phase(false) { [weak self] in
                swap()
                guard self?.sequence == key else { return }
                phase(true) { [weak self] in self?.cancel() }
            }
            return
        }

        // Start the AX handoff in the ease-out tail, once the moving
        // footer covers the last row of the live app. The image remains
        // opaque until BOTH the compositor and the paired frame are ready.
        var landed = false, ready = false, started = false
        let fadeOut = { [weak self] in
            guard let self, self.sequence == key, landed, ready else { return }
            phase(false) { [weak self] in self?.cancel() }
        }
        let handoff = { [weak self] in
            guard let self, self.sequence == key, !started else { return }
            started = true
            self.finish = { ready = true; fadeOut() }
            swap()
            if self.sequence == key && self.finish != nil {
                DispatchQueue.main.asyncAfter(deadline:.now()+0.25) { [weak self] in
                    guard let self, self.sequence == key else { return }
                    self.paired()
                }
            }
        }
        phase(true) {
            landed = true
            if started { fadeOut() } else { handoff() }
        }
        if image != nil {
            DispatchQueue.main.asyncAfter(deadline:.now()+slide*0.7) { [weak self] in
                guard let self, self.sequence == key, !started,
                      let offset = self.clip.presentation()?.transform.m42,
                      abs(offset) < Layout.tabBar-4 else { return }
                handoff()
            }
        }
    }
}

// Non-key panels keep the app's center click-through, even for an AX window
// in another process. Anchor the gesture in screen space as both edges move.
final class SideHandle: NSView {
    var left = false
    var outer = CGRect.zero
    var resize: (SideDrag,CGFloat,Bool) -> Void = {_,_,_ in}
    private var drag: SideDrag?
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds,cursor:.resizeLeftRight) }
    override func mouseDown(with event:NSEvent) {
        guard let window, let screen = window.screen else { return }
        let start = SideDrag(visible:screen.visibleFrame,outer:outer,
                             startX:window.convertPoint(toScreen:event.locationInWindow).x,left:left)
        if event.clickCount == 2 { drag = nil; resize(start,0,true) }
        else { drag = start }
    }
    private func update(_ event:NSEvent, end:Bool) {
        guard let drag, let window else { return }
        let x = window.convertPoint(toScreen:event.locationInWindow).x
        resize(drag,drag.gap(at:x),end)
    }
    override func mouseDragged(with event:NSEvent) { update(event,end:false) }
    override func mouseUp(with event:NSEvent) { update(event,end:true); drag = nil }
}
