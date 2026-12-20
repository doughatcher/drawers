import SwiftUI
import AppKit

// Keep the library and the user's query local to this Mac. The view is
// detached when switching tabs, so it doesn't need a second window.
@MainActor final class ShortcutsDrawer: EmbeddedDrawer {
    private let chrome: DrawerChrome
    private let library: ShortcutLibrary
    private let surface = NSVisualEffectView()
    private let search = NSSearchField()
    private let navigation=ControlNavigation()
    private var visible = false
    var isPresented: Bool { visible && chrome.selected == .shortcuts && chrome.hasContent }
    private var target: CGRect? { Layout.target(percentage:UserDefaults.standard.integer(forKey:"height")) }

    init(chrome:DrawerChrome, library:ShortcutLibrary) {
        self.chrome = chrome
        self.library = library
        surface.material = .hudWindow
        surface.blendingMode = .behindWindow
        surface.state = .active
        surface.appearance = NSAppearance(named:.darkAqua)
        surface.wantsLayer = true
        surface.layer?.cornerRadius = 15
        surface.layer?.cornerCurve = .continuous
        surface.layer?.masksToBounds = true
        let view = NSHostingView(rootView:ControlStart(library:library,search:search,navigation:navigation))
        view.sizingOptions = []
        view.autoresizingMask = [.width,.height]
        surface.addSubview(view)
    }

    func toggle(showOnly:Bool, switching:Bool) {
        if !showOnly && isPresented && chrome.contentIsKey {
            visible = false
            chrome.slideContent(opening:false) { [weak self] in self?.putAway(keepChrome:false) }
            return
        }
        guard let frame = target else { return }
        let enter = !switching && !isPresented
        visible = true
        if enter || switching {navigation.library=false}
        navigation.active=true
        surface.setFrameSize(frame.size)
        surface.layoutSubtreeIfNeeded()
        chrome.show(frame,controls:nil,content:surface,focus:navigation.library ? search : surface,tab:.shortcuts)
        if enter { chrome.slideContent(opening:true) {} }
        Task { [library] in await library.refresh() }
    }
    func refreshSize(_ requested:CGRect?) {
        guard isPresented, let frame = requested ?? target else { return }
        chrome.show(frame,controls:nil,content:surface,tab:.shortcuts)
    }
    func putAway(keepChrome:Bool) {
        visible = false
        navigation.active=false
        chrome.cancelSlide()
        if !keepChrome && chrome.selected == .shortcuts { chrome.hide() }
    }
}

private struct LibrarySearch: NSViewRepresentable {
    let field: NSSearchField
    @ObservedObject var library: ShortcutLibrary
    final class Delegate: NSObject, NSSearchFieldDelegate {
        let library: ShortcutLibrary
        init(_ library:ShortcutLibrary) { self.library = library }
        func controlTextDidChange(_ note:Notification) {
            if let field = note.object as? NSSearchField { library.query = field.stringValue }
        }
    }
    func makeCoordinator() -> Delegate { Delegate(library) }
    func makeNSView(context:Context) -> NSSearchField {
        field.controlSize = .large
        field.placeholderString = "Search shortcuts"
        field.setAccessibilityLabel("Search shortcuts")
        field.delegate = context.coordinator
        return field
    }
    func updateNSView(_ view:NSSearchField,context:Context) {
        if view.stringValue != library.query { view.stringValue = library.query }
    }
}

private extension ShortcutGroup {
    var symbol: String {
        switch self {
        case .all: "square.grid.2x2.fill"
        case .pinned: "pin.fill"
        case .car: "car.side.fill"
        case .desktop: "display"
        case .lights: "lightbulb.2.fill"
        case .room: "lightbulb.fill"
        case .ungrouped: "tray"
        case .group: "folder.fill"
        }
    }
    var tint: Color {
        switch self {
        case .car: .cyan
        case .desktop: .mint
        case .lights,.room: .yellow
        case .pinned: .orange
        case .all: .indigo
        default: .purple
        }
    }
}

private struct GroupEdit {
    let room: Bool
    var old: ShortcutGroup?
    var deleting = false
    var title: String {
        let noun = room ? "Room" : "Group"
        return deleting ? "Remove \(noun)?" : (old == nil ? "New \(noun)" : "Rename \(noun)")
    }
}

struct ShortcutShelf: View {
    @ObservedObject var library: ShortcutLibrary
    let search: NSSearchField
    @State private var edit: GroupEdit?
    @State private var name = ""
    @FocusState private var editing: Bool
    private var current: ShortcutGroup { library.selection }
    private var searching: Bool { !library.query.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }
    private var title: String { searching ? "Search Results" : current == .car ? "My Car" : current.title }
    private var destinations: [ShortcutGroup] { library.destinations }
    private func start(_ change:GroupEdit) {
        name = change.old?.title ?? ""
        edit = change
        editing = !change.deleting
    }
    private func finish() {
        edit = nil
        search.window?.makeFirstResponder(search)
    }
    private func save(_ change:GroupEdit) {
        if change.deleting, let old = change.old { library.removeGroup(old) }
        else if !library.saveGroup(name,room:change.room,replacing:change.old) { return }
        finish()
    }

    var body: some View {
        GeometryReader { proxy in
            let compact = proxy.size.width < 785
            let inset: CGFloat = compact ? 16 : (proxy.size.width > 1150 ? 34 : 22)
            ZStack {
                HStack(spacing:0) {
                    if !compact {
                        sidebar.frame(width:proxy.size.width > 1150 ? 226 : 192)
                        Divider().opacity(0.55)
                    }
                    VStack(alignment:.leading,spacing:0) {
                        toolbar(compact:compact).padding(.horizontal,inset)
                            .padding(.vertical,proxy.size.height < 420 ? 10 : 18)
                        if let status = library.status {
                            HStack {
                                Label(status,systemImage:"exclamationmark.circle").foregroundStyle(.orange)
                                Spacer()
                                Button { library.status = nil } label: { Image(systemName:"xmark") }
                                    .buttonStyle(.plain).accessibilityLabel("Dismiss message")
                            }.padding(.horizontal,inset).padding(.bottom,8)
                        }
                        content(inset:inset,height:proxy.size.height)
                    }
                    .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
                }.disabled(edit != nil).accessibilityHidden(edit != nil)
                if let edit { editor(edit) }
            }
        }
        .background(LinearGradient(colors:[Color(red:0.10,green:0.14,blue:0.21).opacity(0.83),
                                          Color(red:0.052,green:0.062,blue:0.09).opacity(0.88)],
                                   startPoint:.topLeading,endPoint:.bottomTrailing))
        .environment(\.colorScheme,.dark)
    }

    private var sidebar: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:10) {
                Image(systemName:"square.stack.3d.up.fill").font(.system(size:21))
                    .foregroundStyle(.mint.gradient)
                Text("Shortcuts").font(.system(size:20,weight:.semibold))
            }.padding(.leading,12).frame(height:65)
            ScrollView {
                VStack(spacing:3) {
                    row(.all)
                    row(.pinned)
                    heading("Groups",room:false)
                    ForEach(destinations.filter { !$0.isLighting }) { group in row(group) }
                    heading("Lighting",room:true)
                    ForEach(destinations.filter(\.isLighting)) { group in row(group) }
                }.padding(.bottom,16)
            }
            Divider().padding(.horizontal,10)
            openApp(compact:false).padding(.vertical,15).padding(.leading,10)
        }.padding(.horizontal,11).background(.white.opacity(0.038))
    }

    private func heading(_ title:String,room:Bool) -> some View {
        HStack {
            Text(title).font(.system(size:12,weight:.semibold))
            Spacer()
            Button { start(GroupEdit(room:room)) } label: {
                Image(systemName:"plus").frame(width:22,height:22).contentShape(Rectangle())
            }.help(room ? "Add a room" : "Add a group")
                .accessibilityLabel(room ? "Add a room" : "Add a group")
        }.padding(.horizontal,11).padding(.top,14).foregroundStyle(.secondary).buttonStyle(.plain)
    }
    private func row(_ group:ShortcutGroup) -> some View {
        let active = current == group && !searching
        return Button { library.select(group) } label: {
            HStack(spacing:9) {
                Image(systemName:group.symbol).frame(width:19).foregroundStyle(active ? Color.white : group.tint)
                Text(group == .car && library.hasTucson ? "Tucson" : group.title).lineLimit(1)
                Spacer(minLength:0)
                Text("\(library.entries(group).count)").font(.caption.monospacedDigit()).opacity(active ? 0.86 : 0.55)
            }.font(.system(size:14,weight:active ? .semibold : .regular))
                .padding(.horizontal,11).frame(height:35).contentShape(Rectangle())
                .background(active ? Color.accentColor.opacity(0.84) : Color.clear,in:RoundedRectangle(cornerRadius:10))
        }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
            .contextMenu { editActions(group) }
    }
    @ViewBuilder private func editActions(_ group:ShortcutGroup) -> some View {
        if library.groups.created.contains(group) {
            Button("Rename…") { start(GroupEdit(room:group.isRoom,old:group)) }
            Button("Remove…",role:.destructive) { start(GroupEdit(room:group.isRoom,old:group,deleting:true)) }
        }
    }
    private func openApp(compact:Bool) -> some View {
        Button {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.shortcuts") {
                NSWorkspace.shared.open(url)
            }
        } label: {
            if compact { Image(systemName:"arrow.up.forward.app").frame(width:24,height:24) }
            else { Label("Open Shortcuts",systemImage:"arrow.up.forward.app").foregroundStyle(.secondary) }
        }.buttonStyle(.plain).help("Open Shortcuts").accessibilityLabel("Open Shortcuts")
    }
    private func toolbar(compact:Bool) -> some View {
        HStack(spacing:12) {
            if compact {
                Menu {
                    ForEach([ShortcutGroup.all,.pinned] + destinations) { group in
                        Button { library.select(group) } label: { Label(group.title,systemImage:group.symbol) }
                    }
                    Divider()
                    Button("New Group…") { start(GroupEdit(room:false)) }
                    Button("New Room…") { start(GroupEdit(room:true)) }
                } label: { Image(systemName:"sidebar.left") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Groups and rooms")
            }
            Text(title).font(.system(size:compact ? 19 : 23,weight:.semibold)).lineLimit(1).truncationMode(.tail)
            if library.groups.created.contains(current) && !searching {
                Menu { editActions(current) } label: { Image(systemName:"ellipsis.circle") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize().accessibilityLabel("Edit group")
            }
            if !searching && destinations.contains(current) {
                Menu {
                    let ids = Set(library.entries(current).map(\.id))
                    ForEach(library.items.filter { !ids.contains($0.id) }) { item in
                        Button(item.name) { library.move(item,to:current) }
                    }
                    if ids.count == library.items.count { Text("All shortcuts are here") }
                } label: { Image(systemName:"plus.circle").font(.system(size:16)).frame(width:22,height:22) }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .accessibilityLabel("Add shortcut to \(current.title)").help("Move a shortcut to \(current.title)")
            }
            Spacer(minLength:0)
            LibrarySearch(field:search,library:library)
                .frame(minWidth:130,idealWidth:compact ? 170 : 234,maxWidth:compact ? 185 : 270)
            Button { Task { await library.refresh() } } label: {
                Image(systemName:"arrow.clockwise").frame(width:18,height:21)
            }.buttonStyle(.glass).help("Refresh shortcuts").accessibilityLabel("Refresh shortcuts")
                .disabled(library.loading)
            if compact { openApp(compact:true) }
        }
    }

    @ViewBuilder private func content(inset:CGFloat,height:CGFloat) -> some View {
        let entries = searching ? library.matches : library.entries(current)
        if library.items.isEmpty && library.loading {
            ProgressView().frame(maxWidth:.infinity,maxHeight:.infinity)
        } else if entries.isEmpty {
            let empty = library.items.isEmpty
            ContentUnavailableView(empty ? "No shortcuts yet" : searching ? "No matching shortcuts" : "No shortcuts here yet",
                systemImage:searching ? "magnifyingglass" : current.symbol,
                description:Text(empty ? "Create one in Shortcuts, then refresh." : searching ? "Try another name." :
                    current == .pinned ? "Choose Pin from a shortcut’s menu." : "Click + beside the title to move a shortcut here."))
        } else {
            ScrollView {
                VStack(alignment:.leading,spacing:20) {
                    if searching { grid(entries) }
                    else if current == .car {
                        if library.hasTucson { TucsonBanner(height:min(248,max(118,height*0.33))) }
                        section("Controls",entries.sorted { CarControl.rank($0.name) < CarControl.rank($1.name) })
                    } else if current == .all && !library.pinned.isEmpty {
                        section("Pinned",library.pinned)
                        if !library.others.isEmpty { section("Library",library.others) }
                    } else if current == .lights {
                        let unassigned = entries.filter { library.groups.group(for:$0) == .lights }
                        let rooms = destinations.filter(\.isRoom)
                        if rooms.isEmpty { grid(entries) }
                        else {
                            if !unassigned.isEmpty { section("General",unassigned) }
                            ForEach(rooms) { room in
                                let items = library.entries(room)
                                if !items.isEmpty { section(room.title,items) }
                            }
                        }
                    } else { grid(entries) }
                }.padding(.horizontal,inset).padding(.bottom,22)
            }.id(searching ? "search" : current.title)
        }
    }
    private func section(_ title:String,_ entries:[AppleShortcut]) -> some View {
        VStack(alignment:.leading,spacing:11) {
            Text(title).font(.system(size:16,weight:.semibold)).accessibilityAddTraits(.isHeader)
            grid(entries)
        }
    }
    private func grid(_ entries:[AppleShortcut]) -> some View {
        let controls = current == .car && !searching
        return LazyVGrid(columns:[GridItem(.adaptive(minimum:controls ? 248 : 214),spacing:12)],spacing:12) {
            ForEach(entries) { item in ShortcutTile(library:library,item:item) }
        }
    }
    private func editor(_ change:GroupEdit) -> some View {
        ZStack {
            Color.black.opacity(0.38).onTapGesture { finish() }
            VStack(alignment:.leading,spacing:15) {
                Text(change.title).font(.title3.bold())
                if change.deleting {
                    Text("Shortcuts in “\(name)” will return to automatic grouping. Your Apple shortcuts will stay intact.")
                        .fixedSize(horizontal:false,vertical:true)
                } else {
                    TextField(change.room ? "Room name" : "Group name",text:$name)
                        .textFieldStyle(.roundedBorder).controlSize(.large).focused($editing)
                        .onSubmit { save(change) }
                    if !name.isEmpty && library.groups.named(name,room:change.room,items:library.items,replacing:change.old) == nil {
                        Text("Choose a unique name of up to 40 characters.").font(.callout).foregroundStyle(.secondary)
                    }
                }
                HStack {
                    Spacer()
                    Button("Cancel") { finish() }.keyboardShortcut(.cancelAction)
                    Button(change.deleting ? "Remove" : "Save",role:change.deleting ? .destructive : nil) {
                        save(change)
                    }.buttonStyle(.borderedProminent)
                        .disabled(!change.deleting && library.groups.named(name,room:change.room,items:library.items,replacing:change.old) == nil)
                }
            }.padding(22).frame(width:350).background(.regularMaterial,in:RoundedRectangle(cornerRadius:21))
                .overlay(RoundedRectangle(cornerRadius:21).stroke(.white.opacity(0.14)))
                .shadow(color:.black.opacity(0.25),radius:20,y:10)
        }
    }
}

// An illustration only. Never infer the state of the vehicle from the
// existence or exit status of an Apple shortcut.
struct TucsonBanner: View {
    let height: CGFloat
    private static let artwork: NSImage? = {
        guard let url = Bundle.main.url(forResource:"Tucson-Hampton-Grey",withExtension:"svg") else { return nil }
        return NSImage(contentsOf:url)
    }()
    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let narrow = size.width < 670
            ZStack {
                LinearGradient(colors:[Color(red:0.19,green:0.29,blue:0.54),Color(red:0.57,green:0.59,blue:0.79),
                                       Color(red:0.99,green:0.77,blue:0.69),Color(red:0.36,green:0.39,blue:0.59)],
                               startPoint:.top,endPoint:.bottom)
                Canvas { context, size in
                    func point(_ x:Double,_ y:Double) -> CGPoint { CGPoint(x:size.width*x,y:size.height*y) }
                    for i in 0..<60 {
                        let center = point(Double((i*463)%997)/997,Double((i*i*97+17)%397)/980)
                        let r:Double = (i%3 == 0) ? 0.86 : 0.51
                        context.fill(Path(ellipseIn:CGRect(x:center.x,y:center.y,width:r*2,height:r*2)),with:.color(.white.opacity(0.46)))
                    }
                    for layer in 0..<3 {
                        var path = Path()
                        path.move(to:point(0,1))
                        for i in 0...180 {
                            let x = Double(i)/180
                            let phase = x*11+Double(layer)*2
                            let rise = 0.075*sin(phase) + 0.035*sin(phase*2.7) + 0.018*cos(phase*7.2)
                            let y = 0.59+Double(layer)*0.10+rise+0.009*sin(phase*37)
                            path.addLine(to:point(x,y))
                        }
                        path.addLine(to:point(1,1))
                        path.closeSubpath()
                        context.fill(path,with:.color([Color(red:0.48,green:0.46,blue:0.66),
                                                        Color(red:0.32,green:0.34,blue:0.55),
                                                        Color(red:0.19,green:0.23,blue:0.39)][layer]))
                    }
                }
                LinearGradient(colors:[Color(red:0.065,green:0.10,blue:0.20).opacity(0.87),.clear],
                               startPoint:.leading,endPoint:UnitPoint(x:0.62,y:0.5))
                HStack(spacing:0) {
                    VStack(alignment:.leading,spacing:5) {
                        Text("HYUNDAI").font(.system(size:10,weight:.bold)).tracking(2.2).opacity(0.84)
                        Text("Tucson").font(.system(size:narrow ? 30 : 40,weight:.semibold)).tracking(-1)
                        Text("2025  ·  Hampton Grey").font(.system(size:narrow ? 12 : 14,weight:.medium)).opacity(0.88)
                    }.fixedSize().foregroundStyle(.white)
                    Spacer(minLength:0)
                    if let art = Self.artwork {
                        Image(nsImage:art).resizable().scaledToFit()
                            .shadow(color:.black.opacity(0.23),radius:5,y:6)
                            .frame(width:min(size.width*0.62,size.height*2.52))
                            .accessibilityLabel("Hampton Grey Hyundai Tucson")
                    }
                }.padding(.horizontal,narrow ? 22 : min(78,size.width*0.055))
            }
        }.frame(height:height)
            .clipShape(RoundedRectangle(cornerRadius:21))
            .overlay(RoundedRectangle(cornerRadius:21).strokeBorder(.white.opacity(0.16)))
    }
}

private enum CarControl {
    static let order = ["warm","cool","lock","unlock","status","refresh","find"]
    static func rank(_ name:String) -> Int {
        let words = name.lowercased().split { !$0.isLetter }.map(String.init)
        if words.first == "refresh" { return 5 }
        return order.firstIndex(where:words.contains) ?? order.count
    }
}

private struct ShortcutTile: View {
    @ObservedObject var library: ShortcutLibrary
    let item: AppleShortcut
    @State private var hover = false
    private var pinned: Bool { library.pins.contains(item.id) }
    private var group: ShortcutGroup { library.groups.group(for:item) }
    private var appearance: (String,Color) {
        let name = item.name.lowercased()
        let symbols: [(String,String,Color)] = [
            ("unlock","lock.open.fill",.indigo),("lock","lock.fill",.blue),
            ("warm","heat.waves",.orange),("cool","snowflake",.cyan),
            ("refresh","arrow.triangle.2.circlepath",.mint),("status","gauge.with.dots.needle.67percent",.teal),
            ("find","location.fill",.pink),("front door","door.left.hand.closed",.orange),
            ("climate","fan.fill",.cyan),("light","lightbulb.fill",.yellow),("music","music.note",.pink),
            ("sleep","moon.stars.fill",.purple),("display","display.2",.teal),("game","gamecontroller.fill",.indigo),
            ("steam","gamecontroller.fill",.blue),("nintendo","gamecontroller.fill",.red),
            ("shutdown","power",.red),("reboot","restart",.orange),("restart","restart",.orange),
            ("tv","tv.fill",.blue),("desktop","desktopcomputer",.mint),("focus","moon.fill",.indigo),
            ("photo","photo.fill",.orange),("message","message.fill",.green),("coffee","cup.and.saucer.fill",.orange)
        ]
        if let match = symbols.first(where:{ name.contains($0.0) }) { return (match.1,match.2) }
        return group == .ungrouped ? ("square.stack.3d.up.fill",.blue) : (group.symbol,group.tint)
    }
    @ViewBuilder private var actions: some View {
        Button { library.pin(item.id) } label: {
            Label(pinned ? "Unpin" : "Pin",systemImage:pinned ? "pin.slash" : "pin")
        }
        Menu("Move to") {
            Button { library.move(item,to:nil) } label: {
                Label("Automatic",systemImage:library.groups.assignments[item.id] == nil ? "checkmark" : "wand.and.stars")
            }
            Divider()
            ForEach(library.destinations + [.ungrouped]) { destination in
                Button { library.move(item,to:destination) } label: {
                    Label(destination.title,systemImage:group == destination ? "checkmark" : destination.symbol)
                }
            }
        }
    }
    var body: some View {
        let busy = library.running.contains(item.id)
        let done = library.completed.contains(item.id)
        let failed = library.failed.contains(item.id)
        let (symbol,color) = appearance
        HStack(spacing:4) {
            Button { Task { await library.run(item) } } label: {
                HStack(spacing:12) {
                    ZStack {
                        RoundedRectangle(cornerRadius:13).fill(color.opacity(0.19).gradient)
                            .overlay(RoundedRectangle(cornerRadius:13).strokeBorder(color.opacity(0.16)))
                        if busy { ProgressView().controlSize(.small) }
                        else {
                            Image(systemName:done ? "checkmark" : hover ? "play.fill" : symbol)
                                .font(.system(size:19,weight:.medium)).foregroundStyle(done ? .mint : color)
                                .contentTransition(.symbolEffect(.replace))
                        }
                    }.frame(width:42,height:42)
                    VStack(alignment:.leading,spacing:4) {
                        Text(item.name).font(.system(size:14,weight:.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                        if busy || done || failed {
                            Text(busy ? "Running" : done ? "Finished" : "Retry").font(.caption)
                                .foregroundStyle(failed ? Color.orange : .mint)
                        }
                    }
                    Spacer(minLength:0)
                }.frame(maxHeight:.infinity).contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(busy || done).help("Run \(item.name)")
                .accessibilityLabel("Run \(item.name)").onHover { hover = $0 }
            Menu { actions } label: {
                Image(systemName:pinned ? "pin.fill" : "ellipsis")
                    .foregroundStyle(pinned ? Color.mint : Color.white.opacity(0.65))
                    .frame(width:26,height:32).contentShape(Rectangle())
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("Organize \(item.name)").help("Pin or move \(item.name)")
        }.padding(.leading,14).padding(.trailing,8).frame(height:library.selection == .car && library.query.isEmpty ? 88 : 78)
            .background {
                RoundedRectangle(cornerRadius:17)
                    .fill(LinearGradient(colors:[color.opacity(hover ? 0.18 : 0.085),.white.opacity(0.048)],
                                         startPoint:.topLeading,endPoint:.bottomTrailing))
                    .overlay(RoundedRectangle(cornerRadius:17).strokeBorder(.white.opacity(hover ? 0.26 : 0.11)))
            }.contextMenu { actions }
    }
}
