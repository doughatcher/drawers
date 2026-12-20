import AppKit
import ScreenCaptureKit

struct SlideImage {
    let bitmap: CGImage
    // Relative to the bottom left of the window, in points.
    let cover: CGRect?
}

struct SlideTarget {
    let pid: pid_t
    let frame: CGRect
    struct Candidate {
        let pid: pid_t?
        let bundleID: String?
        let frame: CGRect
        let layer: Int
        let onScreen: Bool
    }

    func match(_ windows:[Candidate]) -> Int? {
        guard frame.width >= 280, frame.height >= 160 else { return nil }
        let matches = windows.indices.filter {
            let w = windows[$0]
            return w.pid == pid && w.bundleID == "com.openai.codex" && w.onScreen &&
                   w.layer == 0 && Layout.same(w.frame,frame)
        }
        return matches.count == 1 ? matches[0] : nil
    }
}

// One still, captured only at the user's manual close. No stream, screen
// crop, disk cache or fallback to a different window. Everything is owned
// on the main thread, including the bounded handoff to the reveal panel.
final class CodexSlide {
    static let lifetime: TimeInterval = 120
    private var revision = 0
    private var stored: (window:AXUIElement,frame:CGRect,image:SlideImage,created:TimeInterval)?
    private var pending: ((SlideImage?) -> Void)?
    private var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
    static var enabled: Bool {
        Motion.enabled && UserDefaults.standard.bool(forKey:"codexSlide") && CGPreflightScreenCaptureAccess()
    }

    func discard() {
        revision += 1
        stored = nil
        let callback = pending
        pending = nil
        callback?(nil)
    }

    func take(for session:Session, frame:CGRect) -> SlideImage? {
        defer { discard() }
        guard let stored, session.app.isHidden, CFEqual(stored.window,session.window),
              Layout.same(stored.frame,frame), now-stored.created < Self.lifetime,
              Self.enabled else { return nil }
        return stored.image
    }

    func prepare(_ session:Session, frame:CGRect, cover:CGRect?, completion:@escaping (SlideImage?) -> Void) {
        discard()
        guard session.app.bundleIdentifier == "com.openai.codex", Self.enabled, session.focused else {
            completion(nil)
            return
        }
        let key = revision
        let target = SlideTarget(pid:session.app.processIdentifier,frame:frame)
        pending = completion
        // Don't stall a hotkey on permission, WindowServer or GPU latency.
        DispatchQueue.main.asyncAfter(deadline:.now()+0.12) { [weak self] in
            guard let self, key == self.revision, self.pending != nil else { return }
            self.discard()
        }
        Task { @MainActor [weak self] in
            do {
                let list = try await SCShareableContent.excludingDesktopWindows(true,onScreenWindowsOnly:true)
                guard let self, key == self.revision else { return }
                let windows = list.windows
                let candidates = windows.map {
                    SlideTarget.Candidate(pid:$0.owningApplication?.processID,bundleID:$0.owningApplication?.bundleIdentifier,
                                          frame:$0.frame,layer:$0.windowLayer,onScreen:$0.isOnScreen)
                }
                guard let index = target.match(candidates), session.focused, !session.app.isHidden,
                      session.window.rect == frame, Self.enabled else { self.discard(); return }
                let filter = SCContentFilter(desktopIndependentWindow:windows[index])
                let output = try await SCScreenshotManager.captureScreenshot(
                    contentFilter:filter,configuration:Self.configuration(frame:frame,scale:CGFloat(filter.pointPixelScale)))
                guard key == self.revision else { return }
                guard let bitmap = output.sdrImage, session.focused, !session.app.isHidden,
                      session.window.rect == frame, Self.enabled else { self.discard(); return }
                let image = SlideImage(bitmap:bitmap,cover:cover)
                self.stored = (session.window,frame,image,self.now)
                let callback = self.pending
                self.pending = nil
                callback?(image)
                DispatchQueue.main.asyncAfter(deadline:.now()+Self.lifetime) { [weak self] in
                    if self?.revision == key { self?.discard() }
                }
            } catch {
                if self?.revision == key { self?.discard() }
            }
        }
    }

    static func configuration(frame:CGRect, scale:CGFloat) -> SCScreenshotConfiguration {
        let config = SCScreenshotConfiguration()
        let density = min(max(scale,1),3200/max(1,frame.width),2200/max(1,frame.height))
        config.width = Int((frame.width*density).rounded())
        config.height = Int((frame.height*density).rounded())
        config.dynamicRange = .sdr
        config.showsCursor = false
        config.ignoreShadows = true
        config.includeChildWindows = false
        config.fileURL = nil
        return config
    }
}
