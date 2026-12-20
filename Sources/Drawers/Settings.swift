import SwiftUI
import ServiceManagement

final class SettingsModel: ObservableObject {
    @Published var allowed = AXIsProcessTrusted()
    @Published var status = ""
    @Published var login = SMAppService.mainApp.status == .enabled
    @Published var collapsed = false
    @Published var busy = false
    @Published var canCapture = false
    var setShortcuts: (Bool) -> Void = { _ in }
    var clearSlide: () -> Void = {}
    func allowCapture() {
        canCapture = CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess()
        if !canCapture, let url = URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture") {
            NSWorkspace.shared.open(url)
        }
    }
    var open: (Int) -> Void = { _ in }
    var choose: (AppChoice?) -> Void = { _ in }
    var resize: () -> Void = {}
    var configure: () -> Void = {}
    var toggleBar: () -> Void = {}
    func setLogin(_ value: Bool) {
        do {
            if value { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
            if SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        } catch { status = error.localizedDescription }
        login = SMAppService.mainApp.status == .enabled
    }
    func authorize() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options) {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                NSWorkspace.shared.open(url)
            }
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var hotKeys: HotKeys
    @ObservedObject var tabs: Tabs

    private func shortcutRow(_ id: Int, _ title: String) -> some View {
        HStack {
            Button(title) { model.open(id) }.disabled(!model.allowed || hotKeys.editing != nil)
            Spacer()
            Button { hotKeys.record(id) } label: {
                Text(hotKeys.editing == id ? "Press keys…" : hotKeys.keys[id].label)
                    .font(.body.monospaced()).frame(minWidth: 100)
            }.help("Click to record a new shortcut. Escape cancels.")
            .accessibilityLabel("\(title) shortcut, \(hotKeys.keys[id].label)")
            Menu {
                Button("Record shortcut…") { DispatchQueue.main.async { hotKeys.record(id) } }
                Button("Default (\(Shortcut.defaults[id].label))") { hotKeys.assign(Shortcut.defaults[id],to:id) }
                if id == 0 { Button("Original (⌃⌥`)") { hotKeys.assign(.oldToggle,to:id) } }
                Divider()
                Button("Turn off shortcut") { hotKeys.assign(.off,to:id) }
            } label: { Image(systemName:"ellipsis.circle") }
            .menuStyle(.borderlessButton).fixedSize()
            .accessibilityLabel("Options for \(title)")
        }
    }

    @AppStorage("autoHide") var autoHide = true
    @AppStorage("height") var height = 75
    @AppStorage("coverControls") var coverControls = true
    @AppStorage("animate") var animate = true
    @AppStorage("matchMenuEdge") var matchMenuEdge = false
    @AppStorage("codexSlide") var codexSlide = false
    private var transition: Binding<Int> {
        Binding(get: { !animate ? 0 : (codexSlide ? 2 : 1) }, set: { choice in
            animate = choice != 0
            codexSlide = choice == 2
            if codexSlide { model.canCapture = CGPreflightScreenCaptureAccess() }
            else { model.clearSlide() }
        })
    }
    @AppStorage("rememberBar") var remember = false
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 56,height: 56)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Drawers").font(.system(size: 24, weight: .semibold))
                    Text("Click for icons. Force Click or ⌥-click for the drawer.").foregroundStyle(.secondary)
                }
                Spacer()
                if model.allowed {
                    Label("Accessibility", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                }
            }
            if !model.allowed {
                HStack(spacing: 12) {
                    Image(systemName: "accessibility").font(.title).foregroundStyle(.blue)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Allow Accessibility").font(.headline)
                        Text("Turn on Drawers in System Settings so it can move the windows you choose.")
                            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                    Button("Open Settings…") { model.authorize() }.buttonStyle(.borderedProminent)
                }.padding(12).background(.blue.opacity(0.09), in: RoundedRectangle(cornerRadius: 12))
            }
            if !model.status.isEmpty {
                HStack {
                    Text(model.status).font(.callout).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button { model.status = "" } label: { Image(systemName:"xmark.circle.fill") }.buttonStyle(.plain)
                }.padding(10).background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
            }
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("Menu bar", systemImage: "menubar.rectangle").font(.headline)
                        Spacer()
                        Button("Choose Icons…") { model.configure() }.disabled(model.busy)
                        Button(model.busy ? "Reading icons…" : model.collapsed ? "Show icons" : "Hide icons") { model.toggleBar() }
                            .disabled(model.busy)
                    }
                    Text("Choose apps or use ⌘-drag placement. The chevron toggles their Menu Bar switches and restores them on quit.")
                        .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    Toggle("Remember hidden icons at launch", isOn: $remember)
                }.padding(9)
            }
            GroupBox {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("First tab", systemImage:"macwindow").font(.headline)
                        Spacer()
                        AppChooser(tabs:tabs,select:model.choose)
                    }
                    Toggle("Show Shortcuts tab",isOn:Binding(get:{ tabs.showsShortcuts },set:model.setShortcuts))
                        .help("Search and pin Apple shortcuts beside Terminal. Hiding the tab keeps your pins.")
                    shortcutRow(0, "Toggle drawer")
                    shortcutRow(2, "Switch tabs")
                    shortcutRow(1, "Codex with integrated terminal")
                    if !hotKeys.notice.isEmpty {
                        Text(hotKeys.notice).font(.callout).foregroundStyle(.orange).fixedSize(horizontal:false,vertical:true)
                    } else {
                        Text(hotKeys.editing == nil ? "Click a shortcut to change it." : "Press a key combination or Escape to cancel.")
                            .font(.callout).foregroundStyle(.secondary)
                    }
                    Divider()
                    HStack {
                        Text("Height")
                        Slider(value: Binding(get: { Double(height) }, set: { height = Int($0) }),
                               in: 35...100, step: 1, onEditingChanged: { if !$0 { model.resize() } })
                        Text("\(height)%").monospacedDigit().frame(width: 42, alignment: .trailing)
                    }
                    Toggle("Hide when switching to another app", isOn: $autoHide)
                    HStack {
                        Text("Transition")
                        Picker("Transition",selection:transition) {
                            Text("Instant").tag(0)
                            Text("Glass reveal").tag(1)
                            Text("Codex slide").tag(2)
                        }.labelsHidden().pickerStyle(.segmented)
                    }
                    if codexSlide && animate {
                        HStack {
                            Text(model.canCapture
                                 ? "A still of your last Codex window slides with the tabs. Kept in memory for up to 2 minutes."
                                 : "Codex slide needs Screen Recording access for a temporary window image. Glass reveal is active until allowed.")
                                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                            if !model.canCapture { Button("Allow…") { model.allowCapture() } }
                        }
                    }
                    HStack {
                        Toggle("Match colors along the menu bar edge",isOn:$matchMenuEdge)
                            .help("Samples a 2-point strip while the drawer is open. Requires Screen Recording. Only a color gradient is kept in memory.")
                            .onChange(of:matchMenuEdge) { _,_ in
                                model.canCapture = CGPreflightScreenCaptureAccess()
                                model.resize()
                            }
                        if matchMenuEdge && !model.canCapture && !codexSlide {
                            Button("Allow…") { model.allowCapture() }
                        }
                    }
                    Toggle("Cover traffic lights until hover",isOn:$coverControls)
                        .onChange(of:coverControls) { _,_ in model.resize() }
                        .help("When the app exposes its controls, move the pointer over them to reveal them.")
                    Text("Hiding puts away all windows of the selected app. Show it again with the shortcut or Dock.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false,vertical: true)
                }.padding(9)
            }
            HStack {
                Toggle("Open at login", isOn: Binding(get: { model.login }, set: { model.setLogin($0) }))
                Spacer()
                Button("Quit Drawers") { NSApp.terminate(nil) }
                Button("Done") { NSApp.keyWindow?.close() }.keyboardShortcut(.defaultAction)
            }
        }.padding(22).frame(width: 480).fixedSize(horizontal: false, vertical: true)
    }
}
