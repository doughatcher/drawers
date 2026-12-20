import AppKit
import ApplicationServices

extension AXUIElement {
    func read(_ key: String) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(self, key as CFString, &value) == .success else { return nil }
        return value
    }
    func element(_ key: String) -> AXUIElement? {
        guard let value = read(key), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }
    func flag(_ key: String) -> Bool { read(key) as? Bool == true }
    func settable(_ key: String) -> Bool {
        var ok: DarwinBoolean = false
        return AXUIElementIsAttributeSettable(self, key as CFString, &ok) == .success && ok.boolValue
    }
    @discardableResult func write(_ key: String, _ value: CFTypeRef) -> Bool {
        AXUIElementSetAttributeValue(self, key as CFString, value) == .success
    }
    @discardableResult func perform(_ action: String) -> Bool {
        AXUIElementPerformAction(self, action as CFString) == .success
    }
    var children: [AXUIElement] { read("AXChildren") as? [AXUIElement] ?? [] }
    var rect: CGRect? {
        guard let p = read("AXPosition"), let s = read("AXSize"),
              CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var point = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &point),
              AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: point, size: size)
    }
    func resize(_ size: CGSize) {
        var size = size
        if let value = AXValueCreate(.cgSize, &size) { write("AXSize", value) }
    }
    func move(_ point: CGPoint) {
        var point = point
        if let value = AXValueCreate(.cgPoint, &point) { write("AXPosition", value) }
    }
    func place(_ frame: CGRect) {
        if let rect, Layout.same(rect,frame) { return }
        // Moving a large window to a smaller display can constrain its origin.
        move(frame.origin)
        resize(frame.size)
        move(frame.origin)
    }
    // A third-party app can enforce a minimum width of its own.
    func fitDrawer(_ frame:CGRect) {
        place(frame)
        if let actual = rect, actual.width > frame.width+1 {
            move(CGPoint(x:(frame.midX-actual.width/2).rounded(),y:frame.minY))
        }
    }
    var isCandidate: Bool {
        guard read("AXRole") as? String == "AXWindow",
              let role = read("AXSubrole") as? String,
              ["AXStandardWindow", "AXUnknown"].contains(role),
              let size = rect?.size, size.width >= 280, size.height >= 160 else { return false }
        return flag("AXFullScreen") || flag("AXMinimized") || (settable("AXPosition") && settable("AXSize"))
    }
    var standardWindows: [AXUIElement] {
        (read("AXWindows") as? [AXUIElement] ?? []).filter { $0.isCandidate }
    }
    // Invoke only the app's own enabled, named Terminal menu command.
    // Never type into the focused window, even when the command is unavailable.
    func openTerminal() -> Bool {
        guard let bar = element("AXMenuBar") else { return false }
        let headings = bar.children.filter { ["View","Terminal","Window","File"].contains($0.read("AXTitle") as? String ?? "") }
        for heading in headings {
            for item in heading.children.first?.children ?? [] {
                guard let title = item.read("AXTitle") as? String,
                      ["Open Terminal","Show Terminal","New Terminal","Toggle Terminal"].contains(title),
                      item.flag("AXEnabled") else { continue }
                return item.perform("AXPress")
            }
        }
        return false
    }
}

struct Session {
    let app: NSRunningApplication
    let window: AXUIElement
    let original: CGRect
    let returnTo: NSRunningApplication?
    var root: AXUIElement { AXUIElementCreateApplication(app.processIdentifier) }
    var valid: Bool { !app.isTerminated && window.rect != nil }
    var sample: WindowPairing.Sample {
        guard !app.isTerminated else { return .closed }
        guard app.isActive, !app.isHidden else { return .background }
        guard let rect = window.rect else {
            var role: CFTypeRef?
            let result = AXUIElementCopyAttributeValue(window,kAXRoleAttribute as CFString,&role)
            return result == .invalidUIElement ? .closed : .unavailable
        }
        guard !window.flag("AXMinimized"), !window.flag("AXFullScreen") else { return .background }
        guard let focused = root.element("AXFocusedWindow") else { return .unavailable }
        return CFEqual(focused,window) ? .focused(rect) : .background
    }
    var focused: Bool {
        guard app.isActive, let focus = root.element("AXFocusedWindow") else { return false }
        return CFEqual(window, focus)
    }
}

final class WindowDrawer {
    let bundleID: String
    init(bundleID: String = "com.openai.codex", chrome: DrawerChrome = DrawerChrome()) {
        self.bundleID = bundleID
        self.chrome = chrome
        self.reveal = Reveal(menuFrost:chrome.menuFrost)
    }
    var report: (String) -> Void = { _ in }
    private var current: Session?
    // Only a session explicitly opened as a drawer can rejoin from the Dock.
    // Keep its original AX handle through an ordinary hide and unhide.
    private var parked: Session? {
        didSet {
            parkedWatch?.invalidate()
            guard parked != nil else { parkedWatch = nil; return }
            parkedAt = now
            let timer = Timer(timeInterval:0.4,repeats:true) { [weak self] _ in
                guard let self, let s = self.parked else { return }
                if s.app.isTerminated { self.parked = nil; self.slide.discard(); return }
                if s.app.isActive { self.externalUnhide(s.app) }
            }
            timer.tolerance = 0.1
            RunLoop.main.add(timer,forMode:.common)
            parkedWatch = timer
        }
    }
    private var parkedWatch: Timer?
    private var parkedAt: TimeInterval = -.infinity
    var rejoinPrimary: () -> Bool = { true }
    deinit { parkedWatch?.invalidate(); tracker?.invalidate() }
    let chrome: DrawerChrome
    private let reveal: Reveal
    private let slide = CodexSlide()
    func discardImage() {
        slide.discard()
        reveal.discardImage()
    }
    private var tracker: Timer?
    private var events: WindowEvents?
    private var pairing = WindowPairing()
    private var requestedFrame: CGRect?
    private var burst = 0
    private var focusEpoch = 0
    private var resumeAfterFullScreen = false
    private var openedFromFullScreen = false
    private var repairEpoch = 0
    private var lastSpaceChange: TimeInterval = -.infinity
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    private var opening = false
    private var handoffFrom: NSRunningApplication?
    private var changingTabs = false
    var isPresented: Bool { current != nil && !hiding }
    private var generation = 0
    private var hiding = false
    private var lastShow: TimeInterval = 0
    private var preferences: UserDefaults { .standard }
    private var animate: Bool {
        preferences.bool(forKey: "animate") && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
    private var target: CGRect? { Layout.target(percentage: preferences.integer(forKey: "height")) }

    private func cancelOpening() {
        generation += 1
        reveal.cancel()
        opening = false
        if let s = current {
            stopTracking()
            if s.app.isHidden { parked = s }
            else if !s.app.isTerminated && !s.window.flag("AXFullScreen") { s.window.place(s.original) }
            current = nil
            chrome.hide()
        }
    }

    func toggle(terminal: Bool = false, showOnly: Bool = false, switching: Bool = false) {
        changingTabs = switching
        if opening && !showOnly && !terminal {
            cancelOpening()
            return
        }
        generation += 1
        reveal.cancel()
        opening = false
        if let s = current, !s.app.isHidden, s.valid, s.focused, !terminal, !showOnly, !hiding {
            hide(manual: true)
            return
        }
        hiding = false
        let token = generation
        let previous = NSWorkspace.shared.frontmostApplication
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).first {
            find(app, previous, token, terminal, attempts: 0)
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            launch(url, previous, token, terminal)
        } else { report("Couldn’t find that app. Choose another app for the first tab.") }
    }

    private func launch(_ url: URL, _ previous: NSRunningApplication?, _ token: Int, _ terminal: Bool) {
        NSWorkspace.shared.openApplication(at: url, configuration: .init()) { [weak self] app, _ in
            DispatchQueue.main.async {
                guard let self, token == self.generation else { return }
                if let app { self.find(app, previous, token, terminal, attempts: 1) }
                else { self.report("Couldn’t launch the selected app.") }
            }
        }
    }

    private func find(_ app: NSRunningApplication, _ previous: NSRunningApplication?, _ token: Int,
                      _ terminal: Bool, attempts: Int) {
        guard token == generation, let frame = target else { return }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.35)
        // Hidden apps can omit AXWindows. Reuse our retained handle without
        // bringing a previously sized window onscreen, even for a single frame.
        if let s = parked, s.app == app, app.isHidden, s.valid, !s.window.flag("AXFullScreen") {
            show(Session(app:app,window:s.window,original:s.original,returnTo:previous == app ? s.returnTo : previous),
                 frame:frame,token:token,terminal:terminal)
            return
        }
        var windows = root.standardWindows
        if app.isHidden && windows.isEmpty {
            root.write("AXHidden", kCFBooleanFalse)
            windows = root.standardWindows
        }
        let focused = root.element("AXFocusedWindow")
        let active = windows.first { w in focused.map { CFEqual($0,w) } == true }
        let existing = [current,parked].compactMap { $0 }.first { session in
            session.app == app && windows.contains { CFEqual(session.window, $0) }
        }
        guard let w = existing?.window ?? active ?? windows.first(where: { !$0.flag("AXMinimized") }) ?? windows.first,
              let original = w.rect else {
            if attempts == 0 && parked?.valid != true, let url = app.bundleURL {
                launch(url, previous, token, terminal)
            } else if attempts < 36 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
                    self?.find(app, previous, token, terminal, attempts: attempts + 1)
                }
            } else { report("No resizable window found. Allow Drawers to control this app in Accessibility, then open a normal window.") }
            return
        }
        guard !w.flag("AXFullScreen") else {
            report("Exit full screen before opening the drawer.")
            return
        }
        let returning = previous?.bundleIdentifier == bundleID || previous == NSRunningApplication.current
            ? existing?.returnTo : previous
        let s = Session(app: app, window: w, original: existing?.original ?? original,
                        returnTo: returning)
        show(s,frame:frame,token:token,terminal:terminal)
    }

    private func show(_ s:Session, frame:CGRect, token:Int, terminal:Bool) {
        let window = s.window
        let root = s.root
        let wasShown = current != nil && s.focused && !s.app.isHidden
        stopTracking()
        current = s
        requestedFrame = frame
        parked = nil
        resumeAfterFullScreen = false
        lastShow = ProcessInfo.processInfo.systemUptime
        if window.flag("AXMinimized") {
            // Only relevant when the user previously minimized it in the Dock.
            window.write("AXMinimized",kCFBooleanFalse)
        }
        // AXSize or AXPosition on a hidden Electron window can unhide it.
        // Do not touch its geometry until the compositor covers the handoff.
        let before = window.rect
        let needsFit = before.map { !Layout.same($0,frame) } ?? true
        let previousApp = NSWorkspace.shared.frontmostApplication
        // The system already animates the desktop when leaving a game.
        // Activate immediately instead of doing a second reveal on top of it.
        if previousApp != s.app {
            openedFromFullScreen = WindowPairing.leavingFullScreen(previousApp,target:frame)
        } else if !wasShown { openedFromFullScreen = false }
        let present = { [weak self] in
            guard let self, token == self.generation else { return }
            if self.opening, let active = NSWorkspace.shared.frontmostApplication,
               active != s.app, active != previousApp, active != NSRunningApplication.current {
                self.cancelOpening()
                return
            }
            self.handoffFrom = previousApp
            if s.app.isHidden {
                if !root.write("AXHidden",kCFBooleanFalse) { s.app.unhide() }
            }
            if needsFit || window.rect.map({ !Layout.same($0,frame) }) == true {
                window.fitDrawer(frame)
            }
            if !s.app.isActive {
                root.write("AXFrontmost",kCFBooleanTrue)
                s.app.activate(options:[])
            }
            window.write("AXMain",kCFBooleanTrue)
            window.perform("AXRaise")
            self.lastShow = ProcessInfo.processInfo.systemUptime
            self.opening = false
            self.settle()
            guard self.current != nil, self.generation == token else { return }
            self.track(s)
            self.checkHiddenActivation()
            if !s.app.isActive { self.scheduleDismissal(for:s) }
            // AppKit can finish unhiding a window a run-loop turn after AXHidden
            // succeeds. Reassert focus only if the previous app is still in front.
            let space = self.lastSpaceChange
            DispatchQueue.main.asyncAfter(deadline:.now()+0.04) { [weak self] in
                guard let self, self.generation == token, self.lastSpaceChange == space, !s.app.isActive,
                      NSWorkspace.shared.frontmostApplication == previousApp || NSApp.isActive else { return }
                root.write("AXFrontmost",kCFBooleanTrue)
                window.write("AXMain",kCFBooleanTrue)
                window.perform("AXRaise")
                s.app.activate(options:[])
            }
            if terminal {
                DispatchQueue.main.asyncAfter(deadline:.now()+0.18) { [weak self] in
                    guard let self, self.generation == token, s.focused else { return }
                    if !s.root.openTerminal() {
                        self.report("Open a local Codex chat, then press Control + ` to open its terminal.")
                    }
                }
            }
        }
        let actual = needsFit ? frame : before ?? frame
        let image = slide.take(for:s,frame:actual)
        if animate && !wasShown && !changingTabs && !openedFromFullScreen {
            opening = true
            reveal.run(frame:actual,opening:true,primary:chrome.primary,showsShortcuts:chrome.showsShortcuts,image:image,tint:chrome.tint,swap:present)
        } else { present() }
    }

    private func attach(_ s:Session, rect:CGRect) {
        var buttons: CGRect?
        if preferences.bool(forKey:"coverControls") {
            let rects = ["AXCloseButton","AXMinimizeButton","AXZoomButton"].compactMap { s.window.element($0)?.rect }
            let group = rects.reduce(CGRect.null) { $0.union($1) }
            // Never cover an inferred position, a toolbar action or document text.
            if rects.count == 3 && group.width < 96 && group.height <= 28 &&
                group.minX < rect.minX+48 && group.maxY < rect.minY+74 && rect.contains(group) {
                buttons = group
            }
        }
        chrome.show(rect,controls:buttons)
    }

    private func stopTracking() {
        burst += 1
        focusEpoch += 1
        tracker?.invalidate()
        tracker = nil
        events = nil
        pairing = WindowPairing()
    }

    private func track(_ s:Session) {
        events = WindowEvents(s) { [weak self] in self?.reconcile() }
        let tracker = Timer(timeInterval:0.25,repeats:true) { [weak self] timer in
            guard let self, self.current != nil else { timer.invalidate(); return }
            self.reconcile()
        }
        self.tracker = tracker
        tracker.tolerance = 0.035
        RunLoop.main.add(tracker,forMode:.common)
    }

    private func reconcile(force:Bool = false) {
        guard let s = current, !opening, !hiding else { return }
        var sample = s.sample
        // A game can hide the menu bar and Dock. Recompute the usable area
        // on the destination display once focus arrives, not under a pointer
        // that may already have moved to a different screen.
        if case .focused(let rect) = sample, now - max(lastShow,lastSpaceChange) < 1,
           NSEvent.pressedMouseButtons == 0, let display = Layout.screen(for:requestedFrame ?? rect),
           let target = Layout.target(percentage:preferences.integer(forKey:"height"),display:display),
           requestedFrame.map({ !Layout.same($0,target) }) ?? true {
            requestedFrame = target
            if !Layout.same(rect,target) {
                s.window.fitDrawer(target)
                sample = s.sample
            }
        }
        let change = pairing.update(sample,visible:chrome.externalFrameVisible,now:now,force:force)
        switch change {
        case .wait: return
        case .attach(let rect):
            attach(s,rect:rect)
            if chrome.externalFrameVisible {
                handoffFrom = nil
                reveal.paired()
            }
        case .detach: chrome.hide()
        case .finish:
            stopTracking()
            reveal.cancel()
            chrome.hide()
            current = nil
        }
    }

    // Activation, Space membership and AX focus can arrive in any order.
    // A new transition invalidates the entire pending series, including
    // work from a different tab that shares the same chrome.
    private func settle() {
        burst += 1
        let token = burst
        reconcile(force:true)
        for delay in [0.012,0.04,0.10,0.22,0.44,0.78] {
            DispatchQueue.main.asyncAfter(deadline:.now()+delay) { [weak self] in
                guard let self, self.burst == token else { return }
                self.reconcile(force:delay == 0.44)
                if delay == 0.78 && self.chrome.hasContent && self.pairing.frame == nil {
                    // Don't keep an unfocused terminal covering the desktop
                    // if activation of the other tab never succeeded.
                    self.chrome.hide()
                }
            }
        }
    }

    func spaceChanged() {
        lastSpaceChange = now
        // Even a finished dismissal can still have a compositor layer on
        // the old Space. Never carry a still or a late activation across it.
        if opening {
            if let s = current, s.app.isActive && !s.app.isHidden {
                generation += 1
                opening = false
                track(s)
            } else {
                cancelOpening()
                slide.discard()
                return
            }
        }
        reveal.cancel()
        if hiding {
            generation += 1
            slide.discard()
            hiding = false
            hide(manual:false)
            return
        }
        slide.discard()
        checkHiddenActivation()
        guard let s = current else { return }
        settle()
        if !s.app.isActive { scheduleDismissal(for:s) }
    }

    // On a swipe back from a full-screen game, macOS can activate the
    // application and put its surface onscreen but still report it hidden.
    // Let regular unhide notifications win first. Never wake a background
    // app or an unmatched window, or activate anything in a later Space.
    private func checkHiddenActivation() {
        repairEpoch += 1
        guard !hiding, !opening, (current != nil || WindowPairing.settled(since:parkedAt,now:now)), let s = current ?? parked, s.app.isActive, s.app.isHidden else { return }
        let epoch = repairEpoch, token = generation
        for delay in [0.12,0.36] {
            DispatchQueue.main.asyncAfter(deadline:.now()+delay) { [weak self] in
                guard let self, self.repairEpoch == epoch, self.generation == token,
                      !self.opening, !self.hiding, let live = self.current ?? self.parked,
                      CFEqual(live.window,s.window), s.app.isActive, s.app.isHidden,
                      let frame = s.window.rect, !s.window.flag("AXFullScreen"), !s.window.flag("AXMinimized"),
                      WindowPairing.needsUnhide(active:s.app.isActive,hidden:s.app.isHidden,
                          frame:frame,windows:WindowPairing.frames(of:s.app)) else { return }
                if delay > 0.2 || !s.app.unhide() { s.root.write("AXHidden",kCFBooleanFalse) }
            }
        }
    }

    func focusChanged() {
        focusEpoch += 1
        checkHiddenActivation()
        if current == nil, let parked, parked.app.isActive {
            externalUnhide(parked.app)
            return
        }
        guard let s = current, !opening, !hiding else { return }
        if s.app.isActive { settle(); return }
        // didActivate can arrive for the previous app between AXHidden and
        // the first focused sample. The reveal has its own bounded timeout.
        if reveal.waitingForPair {
            let front = NSWorkspace.shared.frontmostApplication
            if front == nil || front == s.app || front == handoffFrom || front == NSRunningApplication.current { return }
        }
        reveal.cancel()
        reconcile()
        scheduleDismissal(for:s)
    }

    // Hand off *before* hiding a foreground app, or macOS may select the
    // previous full-screen Space on its own. Finder already owns the desktop.
    // Activating it does not require opening a new Finder window.
    private func returnFocus(_ s:Session, frame:CGRect) {
        guard s.app.isActive, !s.app.isHidden, NSWorkspace.shared.frontmostApplication == s.app else { return }
        let previous = s.returnTo.flatMap { app in
            app != s.app && app != NSRunningApplication.current && !app.isTerminated && !app.isHidden ? app : nil
        }
        let windows = openedFromFullScreen ? [] : previous.map(WindowPairing.frames(of:)) ?? []
        let action = WindowPairing.destination(ownsFocus:s.app.isActive,fromFullScreen:openedFromFullScreen,
                                               windows:windows,visible:WindowPairing.desktop(for:frame))
        switch action {
        case .unchanged: return
        case .previous: previous?.activate(options:[])
        case .desktop:
            if let finder = NSRunningApplication.runningApplications(withBundleIdentifier:"com.apple.finder").first,
               finder != s.app { finder.activate(options:[]) }
        }
    }

    private func scheduleDismissal(for s:Session) {
        guard preferences.bool(forKey:"autoHide") else { return }
        focusEpoch += 1
        let token = focusEpoch
        let delay = max(0.09,0.65-(now-lastShow),0.5-(now-lastSpaceChange))
        DispatchQueue.main.asyncAfter(deadline:.now()+delay) { [weak self] in
            guard let self, token == self.focusEpoch, !s.app.isActive, !self.hiding,
                  self.preferences.bool(forKey:"autoHide"),
                  let front = NSWorkspace.shared.frontmostApplication, front != NSRunningApplication.current else { return }
            self.hide(manual:false)
        }
    }

    private func hide(manual:Bool, keepChrome:Bool = false) {
        stopTracking()
        guard let s = current, !s.window.flag("AXFullScreen") else {
            chrome.hide()
            current = nil
            return
        }
        let rect = s.window.rect
        generation += 1
        let token = generation
        hiding = true
        let dismiss = { [weak self] in
            guard let self, token == self.generation else { return }
            if !keepChrome { self.chrome.hide() }
            self.current = nil
            self.hiding = false
            if manual || keepChrome { self.returnFocus(s,frame:rect ?? s.original) }
            // Keep the last full-size frame while hidden. Neither the Dock nor
            // the app's text layout participates in subsequent transitions.
            if !s.app.isHidden && !s.window.flag("AXMinimized") {
                if !s.root.write("AXHidden",kCFBooleanTrue) { s.app.hide() }
            }
            self.parked = s
            self.resumeAfterFullScreen = !keepChrome && !manual &&
                WindowPairing.leavingFullScreen(NSWorkspace.shared.frontmostApplication,target:rect ?? s.original)
        }
        guard manual && animate, let rect else { dismiss(); return }
        slide.prepare(s,frame:rect,cover:chrome.visibleCover(in:rect)) { [weak self] image in
            guard let self, self.generation == token else { return }
            guard s.app.isActive else { dismiss(); return }
            self.reveal.run(frame:rect,opening:false,primary:self.chrome.primary,showsShortcuts:self.chrome.showsShortcuts,image:image,tint:self.chrome.tint,swap:dismiss)
        }
    }

    func putAway(keepChrome:Bool = false) {
        generation += 1
        discardImage()
        reveal.cancel()
        opening = false
        if current != nil { hide(manual:false,keepChrome:keepChrome) }
    }

    func restore() {
        generation += 1
        discardImage()
        reveal.cancel()
        stopTracking()
        chrome.hide()
        resumeAfterFullScreen = false
        openedFromFullScreen = false
        opening = false
        hiding = false
        if let s = current ?? parked, s.valid, !s.window.flag("AXFullScreen") {
            if current != nil || s.app.isHidden { s.window.place(s.original) }
        }
        current = nil
        parked = nil
    }

    func refreshSize(_ requested:CGRect? = nil) {
        guard let s = current, !hiding, !opening, s.valid, !s.window.flag("AXFullScreen"), let target = requested ?? self.target else { return }
        requestedFrame = target
        s.window.fitDrawer(target)
        reconcile(force:true)
    }

    func externalUnhide(_ app:NSRunningApplication) {
        guard let s = parked, s.app == app, current == nil, !opening, !hiding,
              WindowPairing.settled(since:parkedAt,now:now), app.isActive, !app.isHidden, NSWorkspace.shared.frontmostApplication == app,
              !s.root.flag("AXHidden"), case .focused(let rect) = s.sample,
              rejoinPrimary() else { return }

        // A Dock click may send activation, unhide and AX focus in any
        // order. Claim the parked window once, without reactivating the app
        // or replaying a screenshot over an already visible window.
        generation += 1
        discardImage()
        reveal.cancel()
        parked = nil
        let resumed = Session(app:app,window:s.window,original:s.original,returnTo:nil)
        current = resumed
        requestedFrame = nil
        openedFromFullScreen = resumeAfterFullScreen
        resumeAfterFullScreen = false
        lastShow = now
        if let display = Layout.screen(for:rect) {
            requestedFrame = Layout.target(percentage:preferences.integer(forKey:"height"),display:display)
            if let requestedFrame, !Layout.same(rect,requestedFrame) { s.window.fitDrawer(requestedFrame) }
        }
        track(resumed)
        settle()
    }
}
