import AppKit

enum ShellAction: Equatable {
    case newTab, select(Int), splitRight, splitBottom, closePane, closeTab, nextPane, previousPane
    case nextTab, previousTab

    static func shortcut(_ event: NSEvent) -> Self? {
        guard event.type == .keyDown else { return nil }
        let modifiers = event.modifierFlags.intersection([.command,.shift,.control,.option])
        let key = event.charactersIgnoringModifiers?.lowercased() ?? ""
        if event.keyCode == 48 {
            if modifiers == .control { return .nextTab }
            if modifiers == [.control,.shift] { return .previousTab }
        }
        if modifiers == [.command,.shift] {
            if key == "d" { return .splitBottom }
            if key == "w" { return .closeTab }
        }
        guard modifiers == .command else { return nil }
        switch key {
        case "t": return .newTab
        case "d": return .splitRight
        case "w": return .closePane
        case "]": return .nextPane
        case "[": return .previousPane
        default:
            if let number = Int(key), (1...9).contains(number) { return .select(number-1) }
            return nil
        }
    }
}

struct ShellSummary: Equatable {
    let labels: [String]
    let selected: Int
    let paneCount: Int
    let canRight: Bool
    let canBottom: Bool
}

enum Motion {
    static var enabled: Bool {
        UserDefaults.standard.bool(forKey:"animate") && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }
    static func duration(opening:Bool) -> TimeInterval { opening ? 0.265 : 0.205 }
    static let settle = CAMediaTimingFunction(controlPoints:0.23,0.78,0.23,1)
    static let leave = CAMediaTimingFunction(controlPoints:0.4,0,0.65,1)
}

extension DrawerTint {
    var active: NSColor { dark ? MenuPalette.rgb(0xFAFAFC) : MenuPalette.activeInk }
    var idle: NSColor { dark ? MenuPalette.rgb(0xE3E5EB) : MenuPalette.idleInk }
}

private final class StripButton: NSButton {
    var tapped: () -> Void = {}
    var tint = DrawerTint.cream {
        didSet {
            if let text = labelText { label(text,selected:emphasized,size:labelSize) }
            else { contentTintColor = tint.active }
        }
    }
    private var labelText: String?
    private var emphasized = false
    private var labelSize: CGFloat = 12
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override var acceptsFirstResponder: Bool { false }
    init(symbol: String? = nil, help: String, size: CGFloat = 12) {
        super.init(frame:.zero)
        isBordered = false
        setButtonType(.momentaryPushIn)
        if let symbol {
            image = NSImage(systemSymbolName:symbol,accessibilityDescription:nil)?
                .withSymbolConfiguration(.init(pointSize:size,weight:.medium))
            imagePosition = .imageOnly
        }
        imageHugsTitle = true
        contentTintColor = MenuPalette.activeInk
        setAccessibilityLabel(help)
        toolTip = help
        wantsLayer = true
        layer?.cornerRadius = 11
        target = self
        action = #selector(activate)
    }
    required init?(coder:NSCoder) { fatalError() }
    @objc private func activate() { tapped() }
    func label(_ text:String, selected:Bool, size:CGFloat = 12) {
        labelText = text
        emphasized = selected
        labelSize = size
        let ink = selected ? tint.active : tint.idle
        contentTintColor = ink
        imagePosition = image == nil ? .noImage : .imageLeading
        attributedTitle = NSAttributedString(string:text,attributes:[
            .foregroundColor:ink,.font:NSFont.systemFont(ofSize:size,weight:selected ? .semibold : .medium)])
        setAccessibilityValue(selected ? 1 : 0)
    }
}

// One glass highlight moves between drawer tabs and grows to contain the
// shell tabs. Scrolling is confined to tab names so tools stay within reach.
final class DrawerStrip: NSView {
    var dragHeight: (DrawerDrag,CGFloat,Bool) -> Void = {_,_,_ in}
    private var drag: DrawerDrag?
    override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
    override func hitTest(_ point:NSPoint) -> NSView? {
        let local = convert(point,from:superview)
        if !isHidden && bounds.contains(local) && local.y <= 5 { return self }
        return super.hitTest(point)
    }
    override func resetCursorRects() {
        super.resetCursorRects()
        addCursorRect(CGRect(x:0,y:0,width:bounds.width,height:5),cursor:.resizeUpDown)
    }
    override func mouseDown(with event:NSEvent) {
        guard let window, let screen = window.screen else { return }
        drag = DrawerDrag(visible:screen.visibleFrame,startY:window.convertPoint(toScreen:event.locationInWindow).y,
                          startHeight:screen.visibleFrame.maxY-window.frame.minY,
                          padding:max(0,(screen.visibleFrame.width-window.frame.width)/2))
    }
    override func mouseDragged(with event:NSEvent) {
        if let drag, let window {
            dragHeight(drag,window.convertPoint(toScreen:event.locationInWindow).y,false)
        }
    }
    override func mouseUp(with event:NSEvent) {
        if let drag, let window {
            let y = window.convertPoint(toScreen:event.locationInWindow).y
            if abs(drag.startY-y) > 0.5 { dragHeight(drag,y,true) }
        }
        drag = nil
    }
    private let glass = NSGlassEffectView()
    private let primary = StripButton(symbol:"rectangle.on.rectangle",help:"Codex")
    private let terminal = StripButton(symbol:"terminal",help:"Terminal")
    private let shortcuts = StripButton(symbol:"square.stack.3d.up.fill",help:"Shortcuts")
    private let browser = NSView()
    private let list = NSScrollView()
    private let document = NSView()
    private let tools = NSView()
    private let divider = NSView()
    private let newTab = StripButton(symbol:"plus",help:"New tab  ⌘T")
    private let right = StripButton(symbol:"rectangle.split.2x1",help:"Split right  ⌘D")
    private let down = StripButton(symbol:"rectangle.split.1x2",help:"Split below  ⇧⌘D")
    private let closePane = StripButton(symbol:"xmark",help:"Close focused pane  ⌘W",size:10)
    private let closeTab = StripButton(symbol:"xmark",help:"Close tab  ⇧⌘W",size:9)
    private let more = StripButton(symbol:"chevron.down",help:"All terminal tabs",size:10)
    private var tabButtons = [StripButton]()
    private var summary: ShellSummary?
    private var expanded = true
    private var selectedTab = DrawerTab.primary
    private var onShell: Bool { selectedTab == .terminal }
    var switchTo: (Int)->Void = {_ in}
    var command: (ShellAction)->Void = {_ in}

    override init(frame: NSRect) {
        super.init(frame:frame)
        wantsLayer = true
        glass.style = .regular
        glass.cornerRadius = 15
        glass.tintColor = MenuPalette.selectedFill.withAlphaComponent(0.16)
        glass.effectIsInteractive = true
        addSubview(glass)
        addSubview(primary)
        addSubview(terminal)
        shortcuts.isHidden = true
        addSubview(shortcuts)
        addSubview(browser)
        browser.wantsLayer = true
        browser.layer?.masksToBounds = true
        browser.alphaValue = 0
        browser.addSubview(list)
        browser.addSubview(tools)
        list.drawsBackground = false
        list.horizontalScrollElasticity = .none
        list.documentView = document
        document.wantsLayer = true
        divider.wantsLayer = true
        divider.layer?.backgroundColor = MenuPalette.activeInk.withAlphaComponent(0.19).cgColor
        tools.addSubview(divider)
        primary.tapped = { [weak self] in
            guard let self, self.selectedTab != .primary else { return }
            self.switchTo(0)
        }
        shortcuts.tapped = { [weak self] in
            guard let self, self.selectedTab != .shortcuts else { return }
            self.switchTo(DrawerTab.shortcuts.rawValue)
        }
        terminal.tapped = { [weak self] in
            guard let self else { return }
            if self.onShell {
                self.expanded.toggle()
                self.arrange(animated:true)
            } else { self.expanded = true; self.switchTo(1) }
        }
        for (button, action) in [(newTab,ShellAction.newTab),(right,.splitRight),(down,.splitBottom),(closePane,.closePane)] {
            tools.addSubview(button)
            button.tapped = { [weak self] in self?.command(action) }
        }
        closeTab.tapped = { [weak self] in self?.command(.closeTab) }
        tools.addSubview(more)
        more.tapped = { [weak self] in self?.tabMenu() }
    }
    required init?(coder:NSCoder) { fatalError() }

    private var tint = DrawerTint.cream
    func apply(_ next:DrawerTint) {
        guard tint != next else { return }
        tint = next
        appearance = NSAppearance(named:next.dark ? .darkAqua : .aqua)
        glass.tintColor = (next.dark ? next.color : MenuPalette.selectedFill).withAlphaComponent(0.16)
        divider.layer?.backgroundColor = next.active.withAlphaComponent(0.19).cgColor
        for button in [primary,terminal,shortcuts,newTab,right,down,closePane,closeTab,more] + tabButtons { button.tint = next }
        for (i,button) in tabButtons.enumerated() {
            button.layer?.backgroundColor = i == summary?.selected ? next.active.withAlphaComponent(0.12).cgColor : nil
        }
    }

    func show(primary name:String, tab:DrawerTab, showsShortcuts:Bool, animated:Bool) {
        selectedTab = tab
        let shell = onShell
        shortcuts.isHidden = !showsShortcuts
        shortcuts.label(" Shortcuts",selected:tab == .shortcuts)
        primary.label(" " + String(name.prefix(14)),selected:tab == .primary)
        primary.setAccessibilityLabel(name)
        primary.toolTip = name
        terminal.label(" Terminal",selected:shell)
        arrange(animated:animated)
    }

    func update(_ state: ShellSummary, expand:Bool) {
        let reveal = expand && !expanded
        if expand { expanded = true }
        guard summary != state || reveal else { return }
        let previous = summary
        summary = state
        let countChanged = previous?.labels.count != state.labels.count
        if countChanged {
            tabButtons.forEach { $0.removeFromSuperview() }
            tabButtons = state.labels.indices.map { i in
                let button = StripButton(help:state.labels[i])
                button.tint = tint
                button.tapped = { [weak self] in self?.command(.select(i)) }
                document.addSubview(button)
                return button
            }
            closeTab.removeFromSuperview()
            document.addSubview(closeTab)
        }
        for (i,button) in tabButtons.enumerated() {
            let active = state.selected == i
            let name = state.labels[i]
            button.label(name + (active ? "     " : ""),selected:active,size:11)
            button.setAccessibilityLabel(name)
            button.toolTip = name
            button.layer?.backgroundColor = active ? tint.active.withAlphaComponent(0.12).cgColor : nil
        }
        right.isEnabled = state.canRight
        down.isEnabled = state.canBottom
        arrange(animated:onShell && (countChanged || reveal || (previous?.paneCount == 1) != (state.paneCount == 1)))
    }

    static func listWidth(count:Int, available:CGFloat) -> CGFloat {
        min(CGFloat(count)*94,max(0,available))
    }

    private func arrange(animated:Bool) {
        guard bounds.width > 0 else { return }
        let full = onShell && expanded && summary != nil
        let third = !shortcuts.isHidden
        let tight = full && bounds.width < (third ? 696 : 570)
        let tail:CGFloat = third ? (tight ? 46 : 124) : 0
        shortcuts.imagePosition = tight ? .imageOnly : .imageLeading
        let leading:CGFloat = tight ? 42 : 116
        let base:CGFloat = tight ? 42 : 112
        primary.imagePosition = tight ? .imageOnly : .imageLeading
        terminal.imagePosition = tight ? .imageOnly : .imageLeading
        let hint = onShell ? (expanded ? "Collapse terminal tabs" : "Show terminal tabs") : "Terminal"
        terminal.toolTip = hint
        terminal.setAccessibilityLabel(hint)
        let split = (summary?.paneCount ?? 1) > 1
        let buttonWidth:CGFloat = 29
        let fixed = CGFloat(split ? 4 : 3)*buttonWidth + 14
        let room = max(0,bounds.width-leading-base-fixed-28-tail)
        let overflow = CGFloat(tabButtons.count)*94 > room
        let visibleWidth = Self.listWidth(count:tabButtons.count, available:room-(overflow ? buttonWidth : 0))
        let toolsWidth = fixed + (overflow ? buttonWidth : 0)
        let extra = full ? visibleWidth+toolsWidth : 0
        let start = floor((bounds.width-leading-base-extra-4-tail)/2)
        let first = CGRect(x:start,y:bounds.midY-15,width:leading,height:30)
        let second = CGRect(x:first.maxX+4,y:first.minY,width:base,height:30)
        let last = CGRect(x:second.maxX+extra+4,y:first.minY,width:max(0,tail-4),height:30)
        let target: CGRect
        switch selectedTab {
        case .primary: target = first
        case .terminal: target = CGRect(x:second.minX,y:second.minY,width:base+extra,height:30)
        case .shortcuts: target = last
        }
        let body = CGRect(x:second.maxX,y:second.minY,width:extra,height:30)
        closePane.isHidden = !split
        more.isHidden = !overflow
        divider.frame = CGRect(x:3,y:7,width:1,height:16)
        var x: CGFloat = 8
        for button in [more,newTab,right,down,closePane] where !button.isHidden {
            button.frame = CGRect(x:x,y:2,width:buttonWidth,height:26)
            x += buttonWidth
        }
        list.frame = CGRect(x:0,y:0,width:visibleWidth,height:30)
        document.frame = CGRect(x:0,y:0,width:CGFloat(tabButtons.count)*94,height:30)
        tools.frame = CGRect(x:visibleWidth,y:0,width:toolsWidth,height:30)
        for (index,button) in tabButtons.enumerated() {
            button.frame = CGRect(x:CGFloat(index)*94+1,y:4,width:92,height:22)
            if summary?.selected == index {
                closeTab.frame = CGRect(x:button.frame.maxX-23,y:4,width:22,height:22)
                document.scrollToVisible(button.frame)
            }
        }
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = animated && Motion.enabled ? 0.26 : 0
            ctx.timingFunction = Motion.settle
            primary.animator().frame = first
            terminal.animator().frame = second
            shortcuts.animator().frame = last
            browser.animator().frame = body
            browser.animator().alphaValue = full ? 1 : 0
            glass.animator().frame = target
        }
    }

    private func tabMenu() {
        guard let summary else { return }
        let menu = NSMenu()
        for (i,name) in summary.labels.enumerated() {
            let item = menu.addItem(withTitle:name,action:#selector(pick(_:)),keyEquivalent:"")
            item.target = self
            item.tag = i
            item.state = i == summary.selected ? .on : .off
        }
        menu.popUp(positioning:nil,at:NSPoint(x:0,y:more.bounds.maxY),in:more)
    }
    @objc private func pick(_ item:NSMenuItem) { command(.select(item.tag)) }
}
