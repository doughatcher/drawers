import SwiftUI
import AppKit
import ServiceManagement
import UniformTypeIdentifiers

@MainActor final class App: NSObject, NSApplicationDelegate, NSWindowDelegate {
    lazy var toggleItem = NSStatusBar.system.statusItem(withLength:StatusControls.width)
    let pressure = StatusPressure()
    let model = SettingsModel()
    lazy var icons = Icons(model)
    let hotKeys = HotKeys()
    let tabs = Tabs()
    let popover = NSPanel(contentRect:.zero,styleMask:[.borderless, .nonactivatingPanel],backing:.buffered,defer:false)
    var outsideClick: Any?
    var drawers = [String:WindowDrawer]()
    let chrome = DrawerChrome()
    lazy var shell = TerminalDrawer(chrome:chrome)
    var showing: String?
    var panel: NSWindow?
    var poll: Timer?
    let defaults = UserDefaults.standard
    let smoke = CommandLine.arguments.contains("--smoke-test")
    func connectDrawer() {
        chrome.switchTo = { [weak self] tab in self?.selectTab(tab) }
        chrome.dragHeight = { [weak self] drag, y, finished in
            guard let self, let top = NSScreen.screens.first?.frame.maxY else { return }
            let frame = drag.target(at:y,desktopTop:top)
            if finished { self.defaults.set(drag.percent(at:y),forKey:"height") }
            if self.showing == AppChoice.terminal.id { self.shell.refreshSize(frame) }
            else if let id = self.showing { self.drawers[id]?.refreshSize(frame) }
        }
        chrome.dragSide = { [weak self] drag, gap, finished in
            guard let self, let top = NSScreen.screens.first?.frame.maxY else { return }
            let frame = drag.target(gap:gap,desktopTop:top)
            if finished { self.defaults.set(Double(gap),forKey:"sidePadding") }
            if self.showing == AppChoice.terminal.id { self.shell.refreshSize(frame) }
            else if let id = self.showing { self.drawers[id]?.refreshSize(frame) }
        }
        chrome.lostFocus = { [weak self] in
            DispatchQueue.main.async {
                guard let self, self.showing == AppChoice.terminal.id, !self.chrome.terminalIsKey, self.chrome.canDismiss(),
                      !self.popover.isVisible, self.defaults.bool(forKey:"autoHide") else { return }
                self.shell.putAway()
            }
        }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        defaults.register(defaults:["height":75,"autoHide":true,"animate":true,"coverControls":true])
        connectDrawer()
        toggleItem.autosaveName = "DrawersChevron"
        let button = toggleItem.button!
        pressure.pressureConfiguration = NSPressureConfiguration(pressureBehavior:.primaryDeepClick)
        button.pressureConfiguration = pressure.pressureConfiguration
        button.addGestureRecognizer(pressure)
        button.target = self
        button.action = #selector(click)
        button.sendAction(on:[.leftMouseUp,.rightMouseUp])
        toggleItem.isVisible = true
        chrome.followMenu(button)
        button.setAccessibilityCustomActions([
            NSAccessibilityCustomAction(name:"Switch drawer tabs") { [weak self] in
                self?.togglePanel()
                return true
            }
        ])
        popover.level = .popUpMenu
        popover.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.transient]
        popover.isOpaque = false
        popover.backgroundColor = .clear
        popover.hasShadow = true
        popover.animationBehavior = .utilityWindow
        popover.contentViewController = NSHostingController(rootView:TabPanel(model:model,tabs:tabs,keys:hotKeys,
            show:{ [weak self] index in self?.selectTab(index) },
            choose:{ [weak self] item in self?.choose(item) },
            settings:{ [weak self] in self?.settings() }))
        popover.contentView?.wantsLayer = true
        popover.contentView?.layer?.cornerRadius = 16
        popover.contentView?.layer?.masksToBounds = true
        icons.report = { [weak self] text in self?.report(text) }
        icons.refresh = { [weak self] in self?.refresh() }
        refresh()
        hotKeys.action = { [weak self] id in self?.runAction(Int(id)) }
        let conflicts = hotKeys.register()
        model.toggleBar = { [weak self] in self?.toggle() }
        model.configure = { [weak self] in self?.icons.configure() }
        model.open = { [weak self] id in self?.runAction(id) }
        model.choose = { [weak self] app in self?.choose(app) }
        model.resize = { [weak self] in self?.screens() }
        model.clearSlide = { [weak self] in self?.discardImages() }
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification,
                     NSWorkspace.sessionDidResignActiveNotification] {
            NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(discardImages),name:name,object:nil)
        }
        if defaults.bool(forKey:"codexSlide") {
            model.canCapture = CGPreflightScreenCaptureAccess()
            print("Codex slide access=\(model.canCapture)")
            fflush(stdout)
        }
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(activated),name:NSWorkspace.didActivateApplicationNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(spaceChanged),name:NSWorkspace.activeSpaceDidChangeNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(unhidden(_:)),name:NSWorkspace.didUnhideApplicationNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(screens),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        if smoke {
            settings()
            DispatchQueue.main.asyncAfter(deadline:.now() + 1.0) { self.togglePanel() }
            DispatchQueue.main.asyncAfter(deadline:.now() + 1.8) {
                print("conflicts=\(conflicts) chevron=\(button.window != nil) controls=\(button.bounds) popover=\(self.popover.isVisible) frame=\(self.popover.frame) settings=\(self.panel?.frame.size ?? .zero)")
                NSApp.terminate(nil)
            }
            return
        }
        icons.recover()
        refresh()
        if CommandLine.arguments.contains("--setup") {
            if !model.allowed {
                _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String:true] as CFDictionary)
            }
            print("Drawers: Accessibility=\(model.allowed) keys=\(hotKeys.keys.map { $0.label }) unavailable=\(conflicts) login=\(model.login) height=\(defaults.integer(forKey:"height")) cover=\(defaults.bool(forKey:"coverControls"))")
            fflush(stdout)
        }
        if !model.allowed || !defaults.bool(forKey:"welcomed") || !conflicts.isEmpty || CommandLine.arguments.contains("--setup") {
            defaults.set(true,forKey:"welcomed")
            settings()
        }
        if defaults.bool(forKey:"rememberBar") && defaults.bool(forKey:"wasCollapsed") &&
           defaults.bool(forKey:"iconsConfigured") && !model.collapsed && icons.bridge.hasAccess {
            DispatchQueue.main.asyncAfter(deadline:.now()+2) { [weak self] in self?.collapse() }
        }
    }

    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        toggleItem.isVisible = true
        settings()
        return true
    }
    func applicationWillTerminate(_ notification:Notification) {
        if !smoke { _ = icons.restore() }
        restore()
        shell.shutdown()
        TerminalDrops.shared.cleanup()
    }
    @objc func unhidden(_ note:Notification) {
        if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication, let id = app.bundleIdentifier {
            drawers[id]?.externalUnhide(app,selected:showing == id)
        }
    }
    @objc func activated() {
        guard !popover.isVisible else { return }
        if let showing { drawers[showing]?.focusChanged() }
    }
    @objc func discardImages() { drawers.values.forEach { $0.discardImage() } }
    @objc func spaceChanged() {
        chrome.refreshWallpaper()
        if let showing { drawers[showing]?.spaceChanged() }
    }
    @objc func screens() {
        chrome.refreshWallpaper()
        if showing == AppChoice.terminal.id { shell.refreshSize() }
        else if let showing { drawers[showing]?.refreshSize() }
    }
    func refresh() {
        let left = model.collapsed == Constant.isUsingLTRLanguage
        let symbol = model.busy ? "ellipsis" : (left ? "chevron.left" : "chevron.right")
        let title = model.collapsed ? "Show icons" : "Hide icons"
        toggleItem.button?.image = StatusControls.image(chevron:symbol,ltr:Constant.isUsingLTRLanguage)
        toggleItem.button?.setAccessibilityLabel("Drawers — \(title) or Force Click for the drawer")
        toggleItem.button?.toolTip = "\(title) · Force Click or Option-click for Quake mode\nRight-click for tabs and settings"
    }
    func closeTabs() {
        popover.orderOut(nil)
        if let outsideClick { NSEvent.removeMonitor(outsideClick); self.outsideClick = nil }
    }
    @objc func togglePanel() {
        if popover.isVisible { closeTabs(); return }
        guard let b = toggleItem.button, let window = b.window,
              let screen = NSScreen.screens.first(where:{ $0.frame.contains(NSEvent.mouseLocation) }) ?? window.screen ?? NSScreen.main else { return }
        let hit = StatusControls.promptRect(in:b.bounds,ltr:Constant.isUsingLTRLanguage)
        let anchor = window.convertToScreen(b.convert(hit,to:nil))
        let pointer = NSEvent.mouseLocation
        let center = anchor.insetBy(dx:-6,dy:-6).contains(pointer) ? anchor.midX : pointer.x
        let width: CGFloat = 316
        let height = max(154, popover.contentView?.fittingSize.height ?? 154)
        let x = max(screen.visibleFrame.minX + 8,min(center-width/2,screen.visibleFrame.maxX-width-8))
        let y = min(screen.visibleFrame.maxY,screen.frame.maxY-NSStatusBar.system.thickness)-height-5
        popover.setFrame(CGRect(x:x.rounded(),y:y.rounded(),width:width,height:height),display:true)
        popover.orderFrontRegardless()
        outsideClick = NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown]) { [weak self] _ in
            if !anchor.contains(NSEvent.mouseLocation) && !(abs(NSEvent.mouseLocation.x-center)<13 && NSEvent.mouseLocation.y >= screen.visibleFrame.maxY) { self?.closeTabs() }
        }
    }
    @objc func click() {
        let firm = pressure.click.consume()
        if let event = NSApp.currentEvent, event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            let menu = NSMenu()
            func add(_ label:String, _ action:Selector) { menu.addItem(withTitle:label,action:action,keyEquivalent:"").target = self }
            add(model.collapsed || model.busy ? "Show Menu Bar Icons" : "Hide Menu Bar Icons", #selector(toggle))
            add("Choose Icons…",#selector(configure))
            menu.addItem(.separator())
            add("Toggle \(tabs.active.name)    \(hotKeys.keys[0].label)",#selector(toggleDrawer))
            add("Show Drawer Tabs",#selector(togglePanel))
            add("Switch Tabs    \(hotKeys.keys[2].label)",#selector(switchTabs))
            add("Codex with Terminal    \(hotKeys.keys[1].label)",#selector(openTerminal))
            add("Restore Window Size",#selector(restore))
            menu.addItem(.separator())
            add("Drawers Settings…",#selector(settings))
            add("Quit Drawers",#selector(quit))
            if let button = toggleItem.button { menu.popUp(positioning:nil,at:NSPoint(x:0,y:button.bounds.maxY+4),in:button) }
        } else if firm || NSApp.currentEvent?.modifierFlags.contains(.option) == true { toggleDrawer() }
        else { closeTabs(); toggle() }
    }
    func report(_ text:String) { model.status = text; settings() }
    @objc func settings() {
        closeTabs()
        if panel == nil {
            let host = NSHostingController(rootView:SettingsView(model:model,hotKeys:hotKeys,tabs:tabs))
            let window = NSWindow(contentViewController:host)
            window.styleMask = [.titled,.closable,.fullSizeContentView]
            window.title = "Drawers"
            window.titleVisibility = .hidden
            window.titlebarAppearsTransparent = true
            window.isReleasedWhenClosed = false
            window.delegate = self
            window.center()
            panel = window
        }
        model.allowed = AXIsProcessTrusted()
        model.login = SMAppService.mainApp.status == .enabled
        if defaults.bool(forKey:"codexSlide") { model.canCapture = CGPreflightScreenCaptureAccess() }
        NSApp.activate(ignoringOtherApps:true)
        panel?.makeKeyAndOrderFront(nil)
        poll?.invalidate()
        poll = Timer.scheduledTimer(withTimeInterval:1,repeats:true) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                if self.defaults.bool(forKey:"codexSlide") && !self.model.canCapture && CGPreflightScreenCaptureAccess() {
                    self.model.canCapture = true
                }
                let allowed = AXIsProcessTrusted()
                if allowed != self.model.allowed {
                    self.model.allowed = allowed
                    if CommandLine.arguments.contains("--setup") {
                        print("Accessibility=\(allowed)")
                        fflush(stdout)
                    }
                }
            }
        }
    }
    func windowWillClose(_ notification:Notification) { poll?.invalidate(); hotKeys.cancel() }
    @objc func configure() { icons.configure() }
    @objc func toggle() {
        if model.collapsed || model.busy { icons.expand() } else { collapse() }
    }
    func collapse() {
        guard !["com.stonerl.Thaw","com.dwarvesv.minimalbar"].contains(where:{
            !NSRunningApplication.runningApplications(withBundleIdentifier:$0).isEmpty
        }) else { report("Quit Hidden Bar or Thaw before hiding icons with Drawers."); return }
        icons.collapse(arrow:toggleItem)
    }
    func choose(_ choice:AppChoice?) {
        let fromPopover = popover.isVisible
        closeTabs()
        var app = choice
        if app == nil {
            let picker = NSOpenPanel()
            picker.allowedContentTypes = [.applicationBundle]
            picker.directoryURL = URL(fileURLWithPath:"/Applications")
            picker.prompt = "Choose"
            NSApp.activate(ignoringOtherApps:true)
            guard picker.runModal() == .OK, let url = picker.url, let id = Bundle(url:url)?.bundleIdentifier else { return }
            guard id != AppChoice.terminal.id && id != Bundle.main.bundleIdentifier else {
                report("Choose another first tab. Terminal already has its own tab."); return
            }
            app = AppChoice.builtIns.first { $0.id == id } ?? AppChoice(id:id,name:url.deletingPathExtension().lastPathComponent)
        }
        guard let app else { return }
        if tabs.primary.id != app.id { discardImages() }
        tabs.change(app)
        if fromPopover { selectTab(0) }
    }
    func selectTab(_ index:Int) {
        tabs.select(index)
        display(tabs.active, showOnly:true)
    }
    func runAction(_ id:Int) {
        switch id {
        case 1: openTerminal()
        case 2: switchTabs()
        default: toggleDrawer()
        }
    }
    func display(_ app:AppChoice,showOnly:Bool = false,terminal:Bool = false) {
        closeTabs()
        let embedded = app.id == AppChoice.terminal.id
        if !embedded {
            guard AXIsProcessTrusted() else { settings(); return }
            guard app.url != nil else { report("Couldn’t find \(app.name). Choose another first tab."); return }
        }
        model.status = ""
        panel?.close()
        let wasShell = showing == AppChoice.terminal.id
        let visible = wasShell ? shell.isPresented : showing.flatMap { drawers[$0]?.isPresented } == true
        let switching = showing != app.id && visible
        chrome.primary = tabs.primary.name
        if embedded {
            // Cover the content area before parking the external window.
            // This avoids a flash of the desktop while a new PTY starts.
            let previous = showing.flatMap { drawers[$0] }
            showing = app.id
            shell.toggle(showOnly:showOnly,switching:switching)
            previous?.putAway(keepChrome:true)
            return
        }
        if let showing, showing != app.id {
            if wasShell { shell.putAway(keepChrome:switching) }
            else { drawers[showing]?.putAway(keepChrome:switching) }
        }
        let drawer = drawers[app.id] ?? WindowDrawer(bundleID:app.id,chrome:chrome)
        drawer.report = { [weak self] text in
            guard let self, self.showing == app.id else { return }
            if self.chrome.hasTerminal { self.chrome.hide() }
            self.report(text)
        }
        drawers[app.id] = drawer
        showing = app.id
        drawer.toggle(terminal:terminal,showOnly:showOnly,switching:switching)
    }
    @objc func toggleDrawer() { display(tabs.active) }
    @objc func switchTabs() { selectTab(1-tabs.selection) }
    @objc func openTerminal() {
        if tabs.primary == .codex { tabs.select(0) }
        display(.codex,showOnly:true,terminal:true)
    }
    @objc func restore() {
        shell.putAway()
        drawers.values.forEach { $0.restore() }
        showing = nil
    }
    @objc func quit() {
        guard icons.restore() else { report("Couldn’t restore menu bar icons. Check the switches in System Settings before quitting."); return }
        NSApp.terminate(nil)
    }
}
let app = NSApplication.shared
let delegate = MainActor.assumeIsolated { App() }
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
