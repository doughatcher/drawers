import SwiftUI
import UniformTypeIdentifiers

// Stable persisted positions. Internal tabs never launch external apps.
enum DrawerTab: Int {
    case primary, terminal, shortcuts
    static func enabled(shortcuts:Bool) -> [Self] {
        shortcuts ? [.primary,.terminal,.shortcuts] : [.primary,.terminal]
    }
}

struct AppChoice: Equatable, Identifiable, Codable {
    let id: String
    let name: String
    static let codex = AppChoice(id:"com.openai.codex", name:"Codex")
    static let claude = AppChoice(id:"com.anthropic.claudefordesktop", name:"Claude")
    static let openCode = AppChoice(id:"ai.opencode.desktop", name:"OpenCode")
    static let terminal = AppChoice(id:"com.apple.Terminal", name:"Terminal")
    static let shortcuts = AppChoice(id:"drawers:shortcuts", name:"Shortcuts")
    var tab: DrawerTab {
        if id == Self.terminal.id { return .terminal }
        if id == Self.shortcuts.id { return .shortcuts }
        return .primary
    }
    static let builtIns = [codex, claude, openCode]
    var url: URL? { tab != .primary ? nil : NSWorkspace.shared.urlForApplication(withBundleIdentifier:id) }
}

final class Tabs: ObservableObject {
    private let store: UserDefaults
    @Published private(set) var primary: AppChoice
    @Published private(set) var selection: Int
    @Published private(set) var custom: AppChoice?
    @Published private(set) var showsShortcuts: Bool
    var enabled: [DrawerTab] { DrawerTab.enabled(shortcuts:showsShortcuts) }
    var next: Int { (selection+1) % enabled.count }
    var panelWidth: CGFloat { showsShortcuts ? 410 : 316 }
    var active: AppChoice {
        switch DrawerTab(rawValue:selection) {
        case .terminal: return .terminal
        case .shortcuts: return .shortcuts
        default: return primary
        }
    }
    func setShortcuts(_ enabled:Bool) {
        if !enabled && selection == DrawerTab.shortcuts.rawValue { select(0) }
        showsShortcuts = enabled
        store.set(enabled,forKey:"showShortcutsTab")
    }
    var choices: [AppChoice] { AppChoice.builtIns + (custom.map { [$0] } ?? []) }
    init(store: UserDefaults = .standard) {
        self.store = store
        if let data = store.data(forKey:"customApp"), let item = try? JSONDecoder().decode(AppChoice.self,from:data),
           item.tab == .primary, item.id != Bundle.main.bundleIdentifier { custom = item }
        let id = store.string(forKey:"primaryApp")
        primary = AppChoice.builtIns.first { $0.id == id } ?? .codex
        let show = store.bool(forKey:"showShortcutsTab")
        showsShortcuts = show
        let index = store.integer(forKey:"selectedTab")
        selection = DrawerTab.enabled(shortcuts:show).indices.contains(index) ? index : 0
        if let custom, custom.id == id { primary = custom }
    }
    func select(_ tab: Int) {
        selection = enabled.indices.contains(tab) ? tab : 0
        store.set(selection,forKey:"selectedTab")
    }
    func change(_ item: AppChoice) {
        guard item.tab == .primary, item.id != Bundle.main.bundleIdentifier else { return }
        if !AppChoice.builtIns.contains(item) {
            custom = item
            store.set(try? JSONEncoder().encode(item),forKey:"customApp")
        }
        primary = item
        store.set(item.id,forKey:"primaryApp")
        select(0)
    }
}

struct AppChooser: View {
    @ObservedObject var tabs: Tabs
    let select: (AppChoice?) -> Void
    var body: some View {
        Menu {
            ForEach(tabs.choices) { item in
                if item == .claude && item.url == nil {
                    Button("Get Claude…") { NSWorkspace.shared.open(URL(string:"https://claude.com/download")!) }
                } else {
                    Button {
                        select(item)
                    } label: {
                        if item == tabs.primary { Label(item.name,systemImage:"checkmark") }
                        else { Text(item.name) }
                    }.disabled(item.url == nil)
                }
            }
            Divider()
            Button("Choose Application…") { select(nil) }
        } label: {
            Text(tabs.primary.name).lineLimit(1)
        }.frame(maxWidth:175)
    }
}

struct TabPanel: View {
    @ObservedObject var model: SettingsModel
    @ObservedObject var tabs: Tabs
    @ObservedObject var keys: HotKeys
    let show: (Int) -> Void
    let choose: (AppChoice?) -> Void
    let settings: () -> Void

    private func tab(_ index: Int, _ item: AppChoice) -> some View {
        Button { show(index) } label: {
            HStack(spacing:7) {
                if item == .shortcuts {
                    Image(systemName:"square.stack.3d.up.fill").font(.system(size:18)).frame(width:23,height:23)
                } else if item == .terminal {
                    Image(systemName:"terminal.fill").font(.system(size:21)).frame(width:23,height:23)
                } else if let url = item.url {
                    Image(nsImage:NSWorkspace.shared.icon(forFile:url.path)).resizable().frame(width:23,height:23)
                } else { Image(systemName:"app.dashed") }
                Text(item.name).lineLimit(1).fontWeight(.medium)
            }.frame(maxWidth:.infinity).padding(.vertical,8)
              .background(tabs.selection == index ? Color.accentColor.opacity(0.18) : Color.clear,in:RoundedRectangle(cornerRadius:9))
              .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(tabs.selection == index ? .isSelected : [])
    }
    var body: some View {
        VStack(spacing:12) {
            HStack {
                Text("Drawers").font(.headline)
                Spacer()
                Button(action: settings) { Image(systemName:"gearshape") }.buttonStyle(.plain).help("Drawers Settings")
            }
            HStack(spacing:2) {
                tab(0,tabs.primary)
                tab(1,.terminal)
                if tabs.showsShortcuts { tab(2,.shortcuts) }
            }.padding(3).background(.quaternary,in:RoundedRectangle(cornerRadius:12))
            HStack {
                Text("First tab").foregroundStyle(.secondary)
                Spacer()
                AppChooser(tabs:tabs,select:choose)
            }
            Divider()
            HStack {
                Text("Toggle  \(keys.keys[0].label)")
                Spacer()
                Text("Switch  \(keys.keys[2].label)")
            }.font(.caption).foregroundStyle(.secondary)
        }.padding(15).frame(width:tabs.panelWidth).fixedSize(horizontal:false,vertical:true)
            .background(.regularMaterial,in:RoundedRectangle(cornerRadius:16))
            .overlay(RoundedRectangle(cornerRadius:16).stroke(.secondary.opacity(0.23),lineWidth:1))
    }
}
