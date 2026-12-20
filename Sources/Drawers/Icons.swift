import SwiftUI

struct IconSelection: View {
    struct Item: Identifiable {
        let id: String
        let name: String
        let icon: NSImage
    }
    let apps: [Item]
    let save: (Set<String>?) -> Void
    @State var selected: Set<String>
    @State var automatic: Bool
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Menu bar icons").font(.title2.bold())
            Picker("Hide",selection:$automatic) {
                Text("Left of chevron").tag(true)
                Text("Selected apps").tag(false)
            }.pickerStyle(.segmented).labelsHidden()
            if automatic {
                Text("Hold ⌘ and drag app icons to the left of the chevron. Drawers uses Accessibility to find their positions. With limited access, use Selected apps instead.").fixedSize(horizontal:false,vertical:true)
            } else {
                ScrollView {
                    LazyVStack(alignment:.leading,spacing:7) {
                        ForEach(apps) { app in
                            Toggle(isOn:Binding(get:{selected.contains(app.id)},set:{ value in
                                if value { selected.insert(app.id) } else { selected.remove(app.id) }
                            })) {
                                HStack {
                                    Image(nsImage:app.icon).resizable().frame(width:22,height:22)
                                    Text(app.name).lineLimit(1)
                                }.help(app.id)
                            }
                        }
                    }.padding(8)
                }.frame(height:230).background(.quaternary,in:RoundedRectangle(cornerRadius:10))
            }
            Text("The chevron toggles these apps’ “Allow in the Menu Bar” switches. Show icons before uninstalling. If Drawers stops unexpectedly, reopen it to restore them.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            HStack {
                Button("Cancel") { NSApp.keyWindow?.close() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save") { save(automatic ? nil : selected) }.disabled(!automatic && selected.isEmpty).keyboardShortcut(.defaultAction)
            }
        }.padding(20).frame(width:400).fixedSize(horizontal:false,vertical:true)
    }
}

final class Icons {
    let bridge = MenuBarAllowListBridge.shared
    private let defaults = UserDefaults.standard
    private let inventory = AccessibilityMenuBarInventory()
    private var handle: NativeVisibilityAssertion?
    private var generation = 0
    private var picker: NSWindow?
    private let model: SettingsModel
    var report: (String) -> Void = {_ in}
    var refresh: () -> Void = {}
    init(_ model: SettingsModel) { self.model = model }

    func recover() {
        if bridge.hasRecovery && !bridge.restoreAll() {
            model.collapsed = true
            report("Drawers could not restore the menu bar switches yet. Click Show icons to retry.")
        }
    }
    func access() -> Bool {
        if !bridge.hasAccess { bridge.requestAccess() }
        guard bridge.hasAccess else {
            report("Select group.com.apple.controlcenter.plist in the file picker to enable the icon drawer.")
            return false
        }
        return true
    }
    func configure() {
        guard !model.busy else { return }
        if model.collapsed { expand() }
        guard !model.collapsed, access(), let ids = try? bridge.availableApps() else { return }
        let apps: [IconSelection.Item] = ids.compactMap { id in
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:id) else { return nil }
            let icon = NSWorkspace.shared.icon(forFile:url.path)
            return IconSelection.Item(id:id,name:url.deletingPathExtension().lastPathComponent,icon:icon)
        }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        let prior = Set(defaults.stringArray(forKey:"chosenIcons") ?? [])
        let pickerView = IconSelection(apps:apps, save: { [weak self] selected in
            guard let self else { return }
            self.defaults.set(selected.map { Array($0).sorted() },forKey:"chosenIcons")
            self.defaults.set(true,forKey:"iconsConfigured")
            self.model.status = ""
            self.picker?.close()
        }, selected:prior.intersection(Set(ids)), automatic:prior.isEmpty && !apps.isEmpty && AXIsProcessTrusted() && defaults.bool(forKey:"iconsConfigured"))
        picker?.close()
        let w = NSWindow(contentViewController:NSHostingController(rootView:pickerView))
        w.title = "Choose Icons"
        w.styleMask = [.titled,.closable]
        w.isReleasedWhenClosed = false
        w.center()
        picker = w
        NSApp.activate(ignoringOtherApps:true)
        w.makeKeyAndOrderFront(nil)
    }
    func collapse(arrow:NSStatusItem) {
        guard !model.busy, !model.collapsed else { return }
        guard defaults.bool(forKey:"iconsConfigured") else { configure(); return }
        guard access() else { return }
        model.status = ""
        if let ids = defaults.stringArray(forKey:"chosenIcons"), !ids.isEmpty {
            apply(Set(ids), visible:[])
            return
        }
        guard AXIsProcessTrusted(), let boundary = arrow.button?.window?.frame, boundary.origin != .zero else {
            report("Drawers can’t read icon positions. Choose apps directly in Choose Icons.")
            return
        }
        generation += 1
        let token = generation
        model.busy = true
        refresh()
        inventory.snapshot { [weak self] items in
            guard let self, token == self.generation else { return }
            self.model.busy = false
            let layout = MenuBarLayoutResolver.resolve(inventory:items,separatorFrame:boundary,alwaysHiddenSeparatorFrame:nil,
                displays:MenuBarDisplay.current(),isLTR:Constant.isUsingLTRLanguage,excludingBundle:Bundle.main.bundleIdentifier)
            self.apply(Set(layout.bundles(in:[.hidden])),visible:layout.bundles(in:[.visible]))
        }
    }
    func apply(_ wanted:Set<String>, visible:[String]) {
        let ids = wanted.filter { !$0.hasPrefix("com.apple.") && $0 != Bundle.main.bundleIdentifier }
        guard !ids.isEmpty else {
            refresh()
            report("No eligible app icons were found left of the chevron. Use Choose Icons → Selected apps to pick them directly.")
            return
        }
        bridge.activate(allowedSystemItems:[],allowedBundleIdentifiers:visible,hiddenBundleIdentifiers:ids) { [weak self] result in
            guard let self else { return }
            switch result {
            case .success(let handle):
                if ids.isSubset(of:handle.unmatchedHiddenBundleIdentifiers) || !self.bridge.hasRecovery {
                    self.model.collapsed = !handle.invalidate()
                    self.report("No matching menu bar switches were changed. Choose a running app with a visible icon.")
                } else {
                    self.handle = handle
                    self.model.collapsed = true
                    self.defaults.set(true,forKey:"wasCollapsed")
                }
            case .failure:
                self.model.collapsed = !self.bridge.restoreAll()
                self.report("The menu bar change could not be verified. Check Menu Bar in System Settings.")
            }
            self.refresh()
        }
    }
    @discardableResult func restore() -> Bool {
        generation += 1
        model.busy = false
        if let handle, !handle.invalidate() { return false }
        handle = nil
        return bridge.restoreAll()
    }
    func expand() {
        if bridge.hasRecovery && !access() { return }
        guard restore() else { report("Couldn’t restore icon switches. Try Show icons again or check System Settings → Menu Bar."); return }
        model.collapsed = false
        model.status = ""
        defaults.set(false,forKey:"wasCollapsed")
        refresh()
    }
}
