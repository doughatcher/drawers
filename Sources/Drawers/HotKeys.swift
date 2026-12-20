import Carbon
import AppKit

struct Shortcut: Codable, Equatable {
    let key: UInt32
    let modifiers: UInt32
    let name: String

    static let defaults = [
        Shortcut(key: UInt32(kVK_Space), modifiers: UInt32(controlKey), name: "Space"),
        Shortcut(key: UInt32(kVK_ANSI_T), modifiers: UInt32(controlKey | optionKey), name: "T"),
        Shortcut(key: UInt32(kVK_Space), modifiers: UInt32(controlKey | shiftKey), name:"Space")
    ]
    static let oldToggle = Shortcut(key: UInt32(kVK_ANSI_Grave), modifiers: UInt32(controlKey | optionKey), name: "`")
    static let off = Shortcut(key: 0, modifiers: 0, name: "Off")
    var enabled: Bool { modifiers != 0 }
    var label: String {
        let symbols = [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")]
        return symbols.filter { modifiers & UInt32($0.0) != 0 }.map { $0.1 }.joined() + name
    }
    static func == (lhs: Shortcut, rhs: Shortcut) -> Bool {
        lhs.key == rhs.key && lhs.modifiers == rhs.modifiers
    }
    static func from(_ event: NSEvent) -> Shortcut? {
        let flags = event.modifierFlags
        guard !flags.intersection([.control, .option, .command]).isEmpty else { return nil }
        var mods: UInt32 = 0
        if flags.contains(.control) { mods |= UInt32(controlKey) }
        if flags.contains(.option) { mods |= UInt32(optionKey) }
        if flags.contains(.command) { mods |= UInt32(cmdKey) }
        if flags.contains(.shift) { mods |= UInt32(shiftKey) }
        let names = [kVK_Space: "Space", kVK_Tab: "Tab", kVK_Return: "Return",
                     kVK_ANSI_Grave: "`", kVK_LeftArrow: "←", kVK_RightArrow: "→",
                     kVK_DownArrow: "↓", kVK_UpArrow: "↑", kVK_Delete: "Delete"]
        let code = Int(event.keyCode)
        let functions = [kVK_F1,kVK_F2,kVK_F3,kVK_F4,kVK_F5,kVK_F6,kVK_F7,kVK_F8,kVK_F9,kVK_F10,kVK_F11,kVK_F12]
        let keyName: String
        if let name = names[code] { keyName = name }
        else if let index = functions.firstIndex(of:code) { keyName = "F\(index+1)" }
        else if let value = event.characters(byApplyingModifiers: []), value.count == 1,
                value.unicodeScalars.allSatisfy({ $0.value >= 33 && $0.value < 0xf700 }) {
            keyName = value.uppercased()
        } else { return nil }
        return Shortcut(key: UInt32(code), modifiers: mods, name: keyName)
    }
}

final class HotKeys: ObservableObject {
    private var handler: EventHandlerRef?
    private var bindings = [Int: EventHotKeyRef]()
    private var recorder: Any?
    private var resign: NSObjectProtocol?
    private let store: UserDefaults
    @Published private(set) var keys: [Shortcut]
    @Published private(set) var editing: Int?
    @Published var notice = ""
    var action: (UInt32) -> Void = { _ in }

    init(store: UserDefaults = .standard) {
        self.store = store
        keys = Shortcut.defaults.enumerated().map { index, fallback in
            guard let data = store.data(forKey:"hotkey.\(index)"),
                  let value = try? JSONDecoder().decode(Shortcut.self, from:data) else { return fallback }
            return value
        }
    }

    func register() -> [String] {
        var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(GetApplicationEventTarget(), { _, event, raw in
            guard let raw, let event else { return OSStatus(eventNotHandledErr) }
            var key = EventHotKeyID()
            let result = GetEventParameter(event, EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            guard result == noErr, key.signature == 0x44727772 else { return OSStatus(eventNotHandledErr) }
            let owner = Unmanaged<HotKeys>.fromOpaque(raw).takeUnretainedValue()
            if let editing = owner.editing {
                owner.assign(owner.keys[Int(key.id)], to: editing)
            } else { owner.action(key.id) }
            return noErr
        }, 1, &kind, Unmanaged.passUnretained(self).toOpaque(), &handler)
        guard status == noErr else { notice = "Couldn’t start global shortcuts."; return ["Keyboard shortcuts"] }
        var unavailable = [String]()
        for (index, key) in keys.enumerated() where key.enabled {
            if let ref = bind(key,index) { bindings[index] = ref }
            else { unavailable.append(key.label); keys[index] = .off }
        }
        if !unavailable.isEmpty { notice = "Already in use: \(unavailable.joined(separator: ", ")). Choose another shortcut." }
        return unavailable
    }

    private func bind(_ key: Shortcut, _ index: Int) -> EventHotKeyRef? {
        var ref: EventHotKeyRef?
        guard RegisterEventHotKey(key.key, key.modifiers,
                EventHotKeyID(signature: 0x44727772, id: UInt32(index)), GetApplicationEventTarget(), 0, &ref) == noErr
        else { return nil }
        return ref
    }

    func assign(_ key: Shortcut, to index: Int) {
        cancel()
        notice = ""
        if keys[index] == key && key.enabled { return }
        if key.enabled && keys.contains(key) { notice = "The other action already uses \(key.label)."; return }
        let next = key.enabled ? bind(key,index) : nil
        if key.enabled && next == nil { notice = "\(key.label) is unavailable. Your previous setting is unchanged."; return }
        if let old = bindings.removeValue(forKey:index) { UnregisterEventHotKey(old) }
        bindings[index] = next
        keys[index] = key
        store.set(try? JSONEncoder().encode(key),forKey:"hotkey.\(index)")
    }

    func record(_ index: Int) {
        let wasEditing = editing == index
        cancel()
        notice = ""
        if wasEditing { return }
        editing = index
        resign = NotificationCenter.default.addObserver(forName:NSWindow.didResignKeyNotification,object:nil,queue:.main) {
            [weak self] _ in self?.cancel()
        }
        recorder = NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
            guard let self, self.editing == index else { return event }
            if event.isARepeat { return nil }
            if event.keyCode == kVK_Escape { self.cancel() }
            else if let key = Shortcut.from(event) { self.assign(key,to:index) }
            else { self.notice = "Include Control, Option or Command. Escape cancels." }
            return nil
        }
    }
    func cancel() {
        if let recorder { NSEvent.removeMonitor(recorder) }
        if let resign { NotificationCenter.default.removeObserver(resign) }
        recorder = nil
        resign = nil
        editing = nil
    }
    deinit {
        cancel()
        for ref in bindings.values { UnregisterEventHotKey(ref) }
        if let handler { RemoveEventHandler(handler) }
    }
}
