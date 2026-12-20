import AppKit
import ApplicationServices

// A missing Accessibility reply during a Space change isn't a closed window.
// Hold the last aligned frame briefly, then remove the decoration but keep
// tracking the exact AX element until it goes away or the user dismisses it.
struct WindowPairing {
    enum Sample { case closed, background, unavailable, focused(CGRect) }
    enum Change: Equatable { case wait, detach, finish, attach(CGRect) }
    private(set) var frame: CGRect?
    private var missingSince: TimeInterval?

    mutating func update(_ sample:Sample, visible:Bool, now:TimeInterval, force:Bool = false) -> Change {
        switch sample {
        case .closed:
            self = Self()
            return .finish
        case .focused(let rect):
            missingSince = nil
            guard force || frame != rect || !visible else { return .wait }
            frame = rect
            return .attach(rect)
        case .unavailable:
            let since = missingSince ?? now
            missingSince = since
            if visible && now-since < 0.18 { return .wait }
        case .background:
            missingSince = nil
        }
        guard frame != nil else { return .wait }
        frame = nil
        return .detach
    }

    // NSWorkspace and AX can still report the old foreground state for
    // several turns after AXHidden succeeds. During dismissal only an
    // explicit hotkey may reverse it. The parked observer retries Dock opens.
    static func settled(since parked:TimeInterval,now:TimeInterval) -> Bool {
        now - parked >= 0.25
    }

    static func coversDisplay(_ frame:CGRect, visible:CGRect) -> Bool {
        !visible.isEmpty && frame.insetBy(dx:-1,dy:-1).contains(visible)
    }

    // Use geometry only. The app may have status items, child panels and
    // off-Space windows even when it has no regular window on this desktop.
    static func frames(of app:NSRunningApplication) -> [CGRect] {
        let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements],
                                              kCGNullWindowID) as? [[String:Any]] ?? []
        return info.compactMap { entry in
            guard entry[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier,
                  entry[kCGWindowLayer as String] as? Int == 0,
                  let bounds = entry[kCGWindowBounds as String] as? [String:Any],
                  let rect = CGRect(dictionaryRepresentation:bounds as CFDictionary),
                  rect.width >= 100, rect.height >= 80 else { return nil }
            return rect
        }
    }

    static func desktop(for target:CGRect) -> CGRect? {
        guard let top = NSScreen.screens.first?.frame.maxY,
              let screen = Layout.screen(for:target) else { return nil }
        return Layout.cocoa(screen.visibleFrame,top:top)
    }

    // Borderless games don't always advertise AppKit's fullScreen flag.
    static func leavingFullScreen(_ app:NSRunningApplication?, target:CGRect) -> Bool {
        if NSApp.currentSystemPresentationOptions.contains(.fullScreen) { return true }
        guard let app, let visible = desktop(for:target) else { return false }
        return frames(of:app).contains { coversDisplay($0,visible:visible) }
    }

    enum Destination { case unchanged, previous, desktop }

    static func destination(ownsFocus:Bool, fromFullScreen:Bool, windows:[CGRect], visible:CGRect?) -> Destination {
        guard ownsFocus else { return .unchanged }
        guard !fromFullScreen, let visible, !visible.isEmpty,
              windows.contains(where:{ visible.contains(CGPoint(x:$0.midX,y:$0.midY)) }),
              !windows.contains(where:{ coversDisplay($0,visible:visible) }) else { return .desktop }
        return .previous
    }

    static func needsUnhide(active:Bool, hidden:Bool, frame:CGRect, windows:[CGRect]) -> Bool {
        active && hidden && windows.contains { Layout.same($0,frame) }
    }
}

// AX delivers moves, resizes and focus changes as they happen. Some apps
// support only a subset of these events, so a slow watchdog remains useful.
final class WindowEvents {
    private var observer: AXObserver?
    private let changed: () -> Void
    private var queued = false

    init(_ session: Session, changed:@escaping () -> Void) {
        self.changed = changed
        var ref: AXObserver?
        guard AXObserverCreate(session.app.processIdentifier, { _,_,_,context in
            guard let context else { return }
            Unmanaged<WindowEvents>.fromOpaque(context).takeUnretainedValue().enqueue()
        }, &ref) == .success, let ref else { return }
        observer = ref
        let context = Unmanaged.passUnretained(self).toOpaque()
        for event in [kAXMovedNotification,kAXResizedNotification,kAXWindowMiniaturizedNotification,
                      kAXWindowDeminiaturizedNotification,kAXUIElementDestroyedNotification] {
            AXObserverAddNotification(ref,session.window,event as CFString,context)
        }
        AXObserverAddNotification(ref,session.root,kAXFocusedWindowChangedNotification as CFString,context)
        CFRunLoopAddSource(CFRunLoopGetMain(),AXObserverGetRunLoopSource(ref),.commonModes)
    }
    private func enqueue() {
        guard !queued else { return }
        queued = true
        DispatchQueue.main.async { [weak self] in
            self?.queued = false
            self?.changed()
        }
    }
    deinit {
        if let observer {
            CFRunLoopRemoveSource(CFRunLoopGetMain(),AXObserverGetRunLoopSource(observer),.commonModes)
        }
    }
}
