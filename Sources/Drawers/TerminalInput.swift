import AppKit
import SwiftTerm

enum ShellPaths {
    // Quote each word independently and reject terminal controls, including
    // newlines and escape sequences, even if the foreground job is a TUI.
    static func arguments(_ urls:[URL]) -> String? {
        guard !urls.isEmpty else { return nil }
        var words = [String]()
        for url in urls {
            let path = url.path
            guard url.isFileURL, [nil,"","localhost"].contains(url.host), path.hasPrefix("/"),
                  path.rangeOfCharacter(from:.controlCharacters) == nil else { return nil }
            words.append("'" + path.replacingOccurrences(of:"'",with:"'\\''") + "'")
        }
        return words.joined(separator:" ") + " "
    }
}

// File-backed images use their original path. A screenshot or image with
// only pixel data needs a private local file until the app exits.
@MainActor final class TerminalDrops {
    static let shared = TerminalDrops()
    static let types: [NSPasteboard.PasteboardType] = [.fileURL,.png,.tiff]
    private var folder: URL?
    func cleanup() {
        if let folder { try? FileManager.default.removeItem(at:folder) }
        folder = nil
    }

    func read(_ board:NSPasteboard) -> String? {
        if board.availableType(from:[.fileURL]) != nil {
            let urls = board.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL] ?? []
            return ShellPaths.arguments(urls)
        }
        guard let type = board.availableType(from:[.png,.tiff]), let data = board.data(forType:type),
              data.count < 64*1024*1024, let bitmap = NSBitmapImageRep(data:data),
              let png = bitmap.representation(using:.png,properties:[:]) else { return nil }
        do {
            let fm = FileManager.default
            if folder == nil {
                let dir = fm.temporaryDirectory.appendingPathComponent("Drawers-" + UUID().uuidString,isDirectory:true)
                try fm.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
                folder = dir
            }
            guard let folder else { return nil }
            let file = folder.appendingPathComponent(UUID().uuidString + ".png")
            try png.write(to:file,options:.withoutOverwriting)
            return ShellPaths.arguments([file])
        } catch { return nil }
    }
}

final class DrawerTerminal: LocalProcessTerminalView {
    private func focusPane() {
        window?.makeKeyAndOrderFront(nil)
        window?.makeFirstResponder(self)
    }
    override func draggingEntered(_ sender:NSDraggingInfo) -> NSDragOperation {
        guard sender.draggingSourceOperationMask.contains(.copy),
              sender.draggingPasteboard.availableType(from:TerminalDrops.types) != nil else { return [] }
        return .copy
    }
    override func performDragOperation(_ sender:NSDraggingInfo) -> Bool {
        insertFiles(from:sender.draggingPasteboard)
    }
    @discardableResult func insertFiles(from board:NSPasteboard) -> Bool {
        guard let text = TerminalDrops.shared.read(board) else { return false }
        focusPane()
        pasteText(text)
        return true
    }
    override func paste(_ sender:Any) {
        let board = NSPasteboard.general
        if board.availableType(from:[.fileURL]) != nil ||
            (board.availableType(from:[.string]) == nil && board.availableType(from:TerminalDrops.types) != nil) {
            if !insertFiles(from:board) { NSSound.beep() }
        } else { super.paste(sender) }
    }

    // Some full-screen programs capture the secondary button. Option-right-
    // click deliberately passes that gesture to SwiftTerm's mouse reporting.
    override func rightMouseDown(with event:NSEvent) {
        if event.modifierFlags.contains(.option) { super.rightMouseDown(with:event); return }
        focusPane()
        NSMenu.popUpContextMenu(contextMenu(),with:event,for:self)
    }
    override func rightMouseUp(with event:NSEvent) {
        if event.modifierFlags.contains(.option) { super.rightMouseUp(with:event) }
    }
    override func menu(for event:NSEvent) -> NSMenu? {
        focusPane()
        return contextMenu()
    }
    func contextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        func add(_ title:String,_ action:Selector,_ key:String="",shift:Bool=false,enabled:Bool=true) -> NSMenuItem {
            let item = menu.addItem(withTitle:title,action:action,keyEquivalent:key)
            item.target = self
            item.keyEquivalentModifierMask = shift ? [.command,.shift] : .command
            item.isEnabled = enabled
            return item
        }
        _ = add("Copy",#selector(copy(_:)),"c",enabled:getSelection()?.isEmpty == false)
        _ = add("Paste",#selector(paste(_:)),"v",enabled:NSPasteboard.general.availableType(from:[.string]+TerminalDrops.types) != nil)
        _ = add("Select All",#selector(selectAll(_:)),"a")
        menu.addItem(.separator())
        _ = add("Find…",#selector(findInPane(_:)),"f")
        _ = add("Clear Scrollback",#selector(clearHistory(_:)),"k")
        menu.addItem(.separator())
        let size = superview?.bounds.size ?? bounds.size
        for (i,action) in Self.commands.enumerated() {
            let enabled = (action.0 != .splitRight || SplitDirection.right.fits(size)) &&
                          (action.0 != .splitBottom || SplitDirection.bottom.fits(size))
            if action.0 == .closePane { menu.addItem(.separator()) }
            add(action.1,#selector(runCommand(_:)),action.2,shift:action.3,enabled:enabled).tag = i
        }
        return menu
    }
    private static let commands: [(ShellAction,String,String,Bool)] = [
        (.newTab,"New Tab","t",false), (.splitRight,"Split Right","d",false),
        (.splitBottom,"Split Below","d",true), (.closePane,"Close Pane","w",false),
        (.closeTab,"Close Tab","w",true)
    ]
    @objc private func runCommand(_ item:NSMenuItem) {
        guard let drawer = processDelegate as? TerminalDrawer, window != nil else { return }
        focusPane()
        if drawer.terminal === self { drawer.perform(Self.commands[item.tag].0) }
    }
    @objc func findInPane(_ sender:Any) {
        let item = NSMenuItem()
        item.tag = Int(NSFindPanelAction.showFindPanel.rawValue)
        performFindPanelAction(item)
    }
    @objc func clearHistory(_ sender:Any) { clearScrollback() }
}
