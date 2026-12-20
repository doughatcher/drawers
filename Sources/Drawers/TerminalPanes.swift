import AppKit
import SwiftTerm

enum SplitDirection {
    case right, bottom
    func fits(_ size: CGSize) -> Bool {
        self == .right ? size.width >= 2 * ShellPane.minimum.width + 1
                       : size.height >= 2 * ShellPane.minimum.height + 1
    }
}

final class ShellPane: NSView {
    static let minimum = CGSize(width:214, height:100)
    let terminal: LocalProcessTerminalView
    var directory: String?
    var busy: Bool {
        let process = terminal.process!
        let foreground = tcgetpgrp(process.childfd)
        return process.running && foreground > 0 && foreground != process.shellPid
    }

    init(frame: CGRect, delegate: LocalProcessTerminalViewDelegate) {
        terminal = DrawerTerminal(frame:CGRect(origin:.zero,size:frame.size).insetBy(dx:13,dy:11))
        super.init(frame:frame)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.masksToBounds = true
        layer?.borderColor = MenuPalette.rgb(0xF3E4BA).withAlphaComponent(0.38).cgColor
        autoresizingMask = [.width,.height]
        terminal.autoresizingMask = [.width,.height]
        terminal.font = .monospacedSystemFont(ofSize:14,weight:.regular)
        terminal.nativeForegroundColor = MenuPalette.rgb(0xF5F3EC)
        terminal.nativeBackgroundColor = MenuPalette.rgb(0x15171B).withAlphaComponent(0)
        terminal.caretColor = MenuPalette.rgb(0xF3E4BA)
        terminal.processDelegate = delegate
        terminal.registerForDraggedTypes(TerminalDrops.types)
        addSubview(terminal)
    }
    required init?(coder:NSCoder) { fatalError() }
    override func mouseDown(with event:NSEvent) { window?.makeFirstResponder(terminal) }
    func start(_ config: ShellConfiguration, in directory: String?) {
        terminal.startProcess(executable:config.executable,args:config.arguments,
                              environment:config.environment,currentDirectory:directory ?? config.directory)
    }
    func stop() {
        terminal.processDelegate = nil
        terminal.terminate()
    }
}

private final class PaneSplit: NSSplitView, NSSplitViewDelegate {
    override var dividerColor: NSColor { NSColor.white.withAlphaComponent(0.22) }
    init(frame:CGRect, direction: SplitDirection) {
        super.init(frame:frame)
        isVertical = direction == .right
        dividerStyle = .thin
        autoresizingMask = [.width,.height]
        delegate = self
    }
    required init?(coder:NSCoder) { fatalError() }

    private func minimum(_ view: NSView) -> CGFloat {
        guard let split = view as? PaneSplit, split.subviews.count == 2 else {
            return isVertical ? ShellPane.minimum.width : ShellPane.minimum.height
        }
        let a = minimum(split.subviews[0]), b = minimum(split.subviews[1])
        return split.isVertical == isVertical ? a+b+split.dividerThickness : max(a,b)
    }
    private func limits() -> (CGFloat,CGFloat) {
        let space = max(0,(isVertical ? bounds.width : bounds.height)-dividerThickness)
        guard subviews.count == 2 else { return (0,space) }
        let a = minimum(subviews[0]), b = minimum(subviews[1])
        let factor = min(1,space/(a+b))
        let low = (a*factor).rounded()
        return (low,max(low,space-(b*factor).rounded()))
    }
    func splitView(_ splitView: NSSplitView, constrainMinCoordinate proposedMinimumPosition: CGFloat,
                   ofSubviewAt dividerIndex: Int) -> CGFloat { max(proposedMinimumPosition,limits().0) }
    func splitView(_ splitView: NSSplitView, constrainMaxCoordinate proposedMaximumPosition: CGFloat,
                   ofSubviewAt dividerIndex: Int) -> CGFloat { min(proposedMaximumPosition,limits().1) }
}

// Each tab retains its own split tree, including divider positions and the
// focused pane. Replacing only the affected branch leaves sibling PTYs live.
final class ShellTab: NSView {
    let number: Int
    private(set) var panes: [ShellPane]
    private(set) var active: ShellPane

    init(number: Int, size: CGSize, delegate: LocalProcessTerminalViewDelegate) {
        self.number = number
        let rect = CGRect(origin:.zero,size:size)
        active = ShellPane(frame:rect,delegate:delegate)
        panes = [active]
        super.init(frame:rect)
        autoresizingMask = [.width,.height]
        addSubview(active)
    }
    required init?(coder:NSCoder) { fatalError() }

    func focus(_ pane: ShellPane) {
        active = pane
        for p in panes {
            p.layer?.borderWidth = panes.count > 1 && p === pane ? 1 : 0
            p.layer?.backgroundColor = NSColor.black.withAlphaComponent(p === pane ? 0 : 0.12).cgColor
        }
    }
    func split(_ direction: SplitDirection, delegate: LocalProcessTerminalViewDelegate) -> ShellPane? {
        let old = active
        guard let parent = old.superview, direction.fits(old.bounds.size),
              let index = panes.firstIndex(of:old) else { return nil }
        let group = PaneSplit(frame:old.frame,direction:direction)
        let new = ShellPane(frame:old.bounds,delegate:delegate)
        parent.replaceSubview(old,with:group)
        group.addArrangedSubview(old)
        group.addArrangedSubview(new)
        group.adjustSubviews()
        let length = group.isVertical ? group.bounds.width : group.bounds.height
        group.setPosition(floor((length-group.dividerThickness)/2),ofDividerAt:0)
        panes.insert(new,at:index+1)
        focus(new)
        return new
    }

    func removePane(_ pane: ShellPane) {
        guard let group = pane.superview as? PaneSplit, let parent = group.superview,
              let sibling = group.arrangedSubviews.first(where:{ $0 !== pane }),
              let index = panes.firstIndex(of:pane) else { return }
        let frame = group.frame
        sibling.removeFromSuperview()
        sibling.frame = frame
        parent.replaceSubview(group,with:sibling)
        panes.remove(at:index)
        focus(pane === active ? panes[min(index,panes.count-1)] : active)
    }
}
