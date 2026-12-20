import AppKit

// One status item keeps the prompt on the visible side of the boundary even
// after Command-dragging. A single template lets macOS tint both symbols.
enum StatusControls {
    static let width: CGFloat = 58
    static func promptRect(in rect: NSRect, ltr: Bool) -> NSRect {
        rect.divided(atDistance: rect.width / 2, from: ltr ? .maxXEdge : .minXEdge).slice
    }

    static func image(chevron: String, ltr: Bool) -> NSImage {
        let size = NSSize(width: width - 10, height: 19)
        let prompt = promptRect(in: NSRect(origin: .zero, size: size), ltr: ltr)
        let arrow = promptRect(in: NSRect(origin: .zero, size: size), ltr: !ltr)
        let template = NSImage(size: size, flipped: false) { _ in
            for (symbol, rect, weight) in [(chevron, arrow, NSFont.Weight.semibold), ("terminal", prompt, .medium)] {
                guard let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                    .withSymbolConfiguration(.init(pointSize: 13, weight: weight)) else { continue }
                let dx: CGFloat = rect.minX == 0 ? -2 : 2
                let point = NSPoint(x: (rect.midX - icon.size.width/2 + dx).rounded(),
                                    y: (rect.midY - icon.size.height/2).rounded())
                icon.draw(at: point, from: .zero, operation: .sourceOver, fraction: 1)
            }
            return true
        }
        template.isTemplate = true
        return template
    }
}

// A Force Click returns through pressure stage 1 before mouse-up. Remember
// stage 2 until the ordinary status button action consumes the gesture.
struct ClickPressure {
    private(set) var firm = false
    mutating func begin() { firm = false }
    mutating func observe(_ stage:Int) { if stage >= 2 { firm = true } }
    mutating func consume() -> Bool {
        defer { firm = false }
        return firm
    }
}

final class StatusPressure: NSGestureRecognizer {
    var click = ClickPressure()
    override func mouseDown(with event:NSEvent) { click.begin() }
    override func pressureChange(with event:NSEvent) { click.observe(event.stage) }
    override func mouseUp(with event:NSEvent) { state = .failed }
}
