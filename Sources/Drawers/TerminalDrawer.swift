import AppKit
import SwiftTerm

struct ShellConfiguration {
    let executable: String
    let arguments: [String]
    let directory: String

    static var login: Self {
        let shell = getpwuid(getuid()).map { String(cString:$0.pointee.pw_shell) } ?? ""
        return Self(executable:FileManager.default.isExecutableFile(atPath:shell) ? shell : "/bin/zsh",
                    arguments:["-l"],directory:NSHomeDirectory())
    }

    var environment: [String] {
        // Start with a small login environment, even when launched by an IDE.
        let parent = ProcessInfo.processInfo.environment
        var vars = ["TERM":"xterm-256color", "COLORTERM":"truecolor", "TERM_PROGRAM":"Drawers",
                    "SHELL":executable, "USER":NSUserName(), "LOGNAME":NSUserName(),
                    "HOME":NSHomeDirectory(), "LANG":"en_US.UTF-8", "PATH":"/usr/bin:/bin:/usr/sbin:/sbin"]
        for key in ["SSH_AUTH_SOCK","TMPDIR","LANG","LC_CTYPE"] {
            if let value = parent[key], !value.isEmpty { vars[key] = value }
        }
        return vars.map { "\($0.key)=\($0.value)" }
    }
}

@MainActor protocol EmbeddedDrawer: AnyObject {
    var isPresented: Bool { get }
    func toggle(showOnly:Bool, switching:Bool)
    func refreshSize(_ requested:CGRect?)
    func putAway(keepChrome:Bool)
}

// Only the view is detached on a tab change. The PTY, scrollback, current
// directory and foreground job live until the shell exits or Drawers quits.
@MainActor
final class TerminalDrawer: EmbeddedDrawer, LocalProcessTerminalViewDelegate {
    private let chrome: DrawerChrome
    private let configuration: ShellConfiguration
    private let material = NSVisualEffectView()
    private(set) var tabs = [ShellTab]()
    private var selected = 0
    private var nextNumber = 1
    private var active: ShellTab? { tabs.indices.contains(selected) ? tabs[selected] : nil }
    var terminal: LocalProcessTerminalView? { active?.active.terminal }
    private var confirming = false

    private enum Visibility { case hidden, visible, closing }
    private var visibility = Visibility.hidden
    private var lastAutoStart: TimeInterval?
    private var target: CGRect? { Layout.target(percentage:UserDefaults.standard.integer(forKey:"height")) }
    var isPresented: Bool { chrome.hasTerminal && visibility == .visible }

    init(chrome: DrawerChrome, configuration: ShellConfiguration = .login) {
        self.chrome = chrome
        self.configuration = configuration
        material.material = .hudWindow
        material.blendingMode = .behindWindow
        material.state = .active
        material.appearance = NSAppearance(named:.darkAqua)
        material.wantsLayer = true
        material.layer?.cornerRadius = 15
        material.layer?.cornerCurve = .continuous
        material.layer?.masksToBounds = true
        material.layer?.backgroundColor = NSColor(srgbRed:0.07,green:0.08,blue:0.11,alpha:0.18).cgColor
        chrome.shellCommand = { [weak self] in self?.perform($0) }
        chrome.focusChanged = { [weak self] in self?.focused($0) }
        chrome.canDismiss = { [weak self] in self?.confirming != true }
    }

    private func updateStrip(expand:Bool = false) {
        guard let tab = active else { return }
        let shell = (configuration.executable as NSString).lastPathComponent
        let names = tabs.map { t in
            let name = t.active.directory.map { ($0 as NSString).lastPathComponent } ?? shell
            return "\(t.number)  \(String(name.prefix(7)))"
        }
        let size = tab.active.bounds.size
        chrome.updateShell(ShellSummary(labels:names,selected:selected,paneCount:tab.panes.count,
            canRight:SplitDirection.right.fits(size),canBottom:SplitDirection.bottom.fits(size)),expand:expand)
    }

    private func focused(_ responder:NSResponder?) {
        guard let tab = active, let pane = tab.panes.first(where:{ $0.terminal === responder }),
              pane !== tab.active else { return }
        tab.focus(pane)
        updateStrip()
    }
    private func mount(_ tab:ShellTab, expand:Bool) {
        for view in material.subviews where view is ShellTab && view !== tab { view.removeFromSuperview() }
        tab.frame = material.bounds
        if tab.superview == nil { material.addSubview(tab) }
        if let window = material.window {
            window.makeKeyAndOrderFront(nil)
            window.makeFirstResponder(tab.active.terminal)
        }
        updateStrip(expand:expand)
    }

    private func newTab(expand:Bool) {
        let tab = ShellTab(number:nextNumber,size:material.bounds.size,delegate:self)
        nextNumber += 1
        tabs.append(tab)
        selected = tabs.count-1
        mount(tab,expand:expand)
        tab.active.start(configuration,in:nil)
    }

    private func select(_ index:Int) {
        guard tabs.indices.contains(index) else { return }
        selected = index
        mount(tabs[index],expand:true)
    }

    func perform(_ action:ShellAction) {
        guard let tab = active, isPresented, !confirming else { return }
        switch action {
        case .newTab: newTab(expand:true)
        case .select(let index): select(index)
        case .nextTab: select((selected+1)%tabs.count)
        case .previousTab: select((selected+tabs.count-1)%tabs.count)
        case .nextPane, .previousPane:
            guard let i = tab.panes.firstIndex(of:tab.active) else { return }
            let step = action == .nextPane ? 1 : tab.panes.count-1
            material.window?.makeFirstResponder(tab.panes[(i+step)%tab.panes.count].terminal)
        case .splitRight, .splitBottom:
            let directory = tab.active.directory
            let direction:SplitDirection = action == .splitRight ? .right : .bottom
            guard let added = tab.split(direction,delegate:self) else { NSSound.beep(); return }
            material.window?.makeFirstResponder(added.terminal)
            added.start(configuration,in:directory)
            updateStrip(expand:true)
        case .closePane, .closeTab:
            let panes = action == .closeTab ? tab.panes : [tab.active]
            if panes.count > 1 || panes.contains(where:{ $0.busy }) {
                confirming = true
                let alert = NSAlert()
                alert.messageText = panes.count > 1 ? "Close all \(panes.count) panes in this tab?" : "Close this busy pane?"
                alert.informativeText = "Closing ends the shell and may stop running commands."
                alert.addButton(withTitle:"Cancel")
                alert.addButton(withTitle:"Close")
                alert.window.level = .modalPanel
                let confirmed = alert.runModal() == .alertSecondButtonReturn
                confirming = false
                if let current = self.active { mount(current,expand:false) }
                guard confirmed else { return }
            }
            lastAutoStart = nil
            for pane in panes { remove(pane,from:tab) }
        }
    }

    private func remove(_ pane:ShellPane, from tab:ShellTab) {
        guard let index = tabs.firstIndex(of:tab), tab.panes.contains(pane) else { return }
        let current = tab === active
        pane.stop()
        if tab.panes.count > 1 {
            tab.removePane(pane)
        } else {
            tab.removeFromSuperview()
            tabs.remove(at:index)
            if index < selected { selected -= 1 }
            selected = min(selected,max(0,tabs.count-1))
        }
        guard let active else {
            nextNumber = 1
            // Keep the same glass, window and tab strip. A background exit
            // must never reopen Terminal or take focus back from another tab.
            if isPresented { newTab(expand:false) }
            return
        }
        if current { mount(active,expand:false) } else { updateStrip() }
    }

    func toggle(showOnly:Bool, switching:Bool) {
        if !showOnly && isPresented && chrome.contentIsKey {
            visibility = .closing
            chrome.slideContent(opening:false) { [weak self] in self?.putAway() }
            return
        }
        guard let frame = target else { return }
        let enter = !switching && !isPresented
        visibility = .visible
        material.setFrameSize(frame.size)
        if let active { mount(active,expand:switching) }
        else { newTab(expand:false) }
        chrome.show(frame,controls:nil,content:material,focus:terminal)
        if enter { chrome.slideContent(opening:true) {} }
    }

    func refreshSize(_ requested:CGRect? = nil) {
        guard chrome.hasTerminal, let frame = requested ?? target else { return }
        chrome.show(frame,controls:nil,content:material)
        updateStrip()
    }

    func putAway(keepChrome:Bool = false) {
        visibility = .hidden
        lastAutoStart = nil
        chrome.cancelSlide()
        if !keepChrome && chrome.hasTerminal { chrome.hide() }
    }

    func shutdown() {
        putAway()
        for tab in tabs { tab.panes.forEach { $0.stop() } }
        tabs.removeAll()
    }

    func sizeChanged(source:LocalProcessTerminalView,newCols:Int,newRows:Int) {
        guard source === terminal else { return }
        DispatchQueue.main.async { [weak self] in self?.updateStrip() }
    }
    func setTerminalTitle(source:LocalProcessTerminalView,title:String) {}
    func hostCurrentDirectoryUpdate(source:TerminalView,directory:String?) {
        guard let pane = tabs.lazy.flatMap({ $0.panes }).first(where:{ $0.terminal === source }) else { return }
        if let directory, let url = URL(string:directory), url.isFileURL,
           url.host == nil || url.host == "" || url.host == "localhost",
           FileManager.default.isReadableFile(atPath:url.path) {
            pane.directory = url.path
        } else { pane.directory = nil }
        if source === terminal { updateStrip() }
    }
    func processTerminated(source:TerminalView,exitCode:Int32?) {
        for tab in tabs {
            if let pane = tab.panes.first(where:{ $0.terminal === source }) {
                // Stop an invalid login script or a shell that quits on
                // startup from creating an unbounded restart loop.
                if isPresented && tabs.count == 1 && tab.panes.count == 1 {
                    let now = ProcessInfo.processInfo.systemUptime
                    if let lastAutoStart, now-lastAutoStart < 1 {
                        source.feed(text:"\r\nShell exited immediately. Press Command-W to start a new shell.\r\n")
                        return
                    }
                    lastAutoStart = now
                }
                remove(pane,from:tab)
                return
            }
        }
    }
    func processFailedToStart(source:TerminalView,error:LocalProcessError) {
        source.feed(text:"\r\nPress Command-W to close this pane or Command-T to start a new shell.\r\n")
    }
}
