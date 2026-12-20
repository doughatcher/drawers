import SwiftUI
import AppKit

// Keep the library and the user's query local to this Mac. The view is
// detached when switching tabs, so it doesn't need a second window.
@MainActor final class ShortcutsDrawer: EmbeddedDrawer {
    private let chrome: DrawerChrome
    private let library: ShortcutLibrary
    private let surface = NSVisualEffectView()
    private let search = NSSearchField()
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
        let view = NSHostingView(rootView:ShortcutShelf(library:library,search:search))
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
        surface.setFrameSize(frame.size)
        surface.layoutSubtreeIfNeeded()
        chrome.show(frame,controls:nil,content:surface,focus:search,tab:.shortcuts)
        if enter { chrome.slideContent(opening:true) {} }
        Task { [library] in await library.refresh() }
    }
    func refreshSize(_ requested:CGRect?) {
        guard isPresented, let frame = requested ?? target else { return }
        chrome.show(frame,controls:nil,content:surface,tab:.shortcuts)
    }
    func putAway(keepChrome:Bool) {
        visible = false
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

struct ShortcutShelf: View {
    @ObservedObject var library: ShortcutLibrary
    let search: NSSearchField
    private let columns = [GridItem(.adaptive(minimum:212,maximum:310),spacing:12)]
    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.width < 760
            VStack(alignment:.leading,spacing:0) {
                HStack(spacing:12) {
                    Image(systemName:"square.stack.3d.up.fill").font(.system(size:21,weight:.medium))
                        .foregroundStyle(.mint)
                    Text("Shortcuts").font(.system(size:compact ? 19 : 24,weight:.semibold))
                    Spacer(minLength:0)
                    LibrarySearch(field:search,library:library)
                        .frame(minWidth:125,idealWidth:235,maxWidth:280)
                    Button { Task { await library.refresh() } } label: {
                        Image(systemName:"arrow.clockwise").foregroundStyle(.white).frame(width:20,height:22)
                    }.buttonStyle(.glass).help("Refresh shortcuts").accessibilityLabel("Refresh shortcuts")
                        .disabled(library.loading)
                    Button {
                        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:"com.apple.shortcuts") {
                            NSWorkspace.shared.open(url)
                        }
                    } label: {
                        if compact { Image(systemName:"arrow.up.forward.app").frame(width:20,height:22) }
                        else { Label("Open Shortcuts",systemImage:"arrow.up.forward.app").foregroundStyle(.white).frame(height:22) }
                    }.buttonStyle(.glass).help("Open Shortcuts").accessibilityLabel("Open Shortcuts")
                }.padding(.top,compact ? 16 : 24).padding(.bottom,18)
                if let status = library.status {
                    HStack {
                        Label(status,systemImage:"exclamationmark.circle").foregroundStyle(.orange)
                        Spacer()
                        Button { library.status = nil } label: { Image(systemName:"xmark") }
                            .buttonStyle(.plain).accessibilityLabel("Dismiss message")
                    }.padding(.bottom,12)
                }
                if library.items.isEmpty && library.loading {
                    ProgressView().frame(maxWidth:.infinity,maxHeight:.infinity)
                } else if library.items.isEmpty && library.status != nil {
                    Spacer()
                } else if library.matches.isEmpty {
                    ContentUnavailableView(library.items.isEmpty ? "No shortcuts yet" : "No matching shortcuts",
                        systemImage:library.items.isEmpty ? "square.stack.3d.up" : "magnifyingglass",
                        description:Text(library.items.isEmpty ? "Create one in Shortcuts, then refresh." : "Try another name."))
                } else {
                    ScrollView {
                        VStack(alignment:.leading,spacing:24) {
                            let pins = library.pinned
                            if !pins.isEmpty { section("Pinned",pins,pinned:true) }
                            let rest = library.others
                            if !rest.isEmpty {
                                section(library.query.isEmpty ? (pins.isEmpty ? "All shortcuts" : "Library") : "Results",
                                        rest,pinned:false)
                            }
                        }.padding(.bottom,24)
                    }.id(library.query)
                }
            }.padding(.horizontal,compact ? 16 : 30)
        }
        .background(LinearGradient(colors:[Color(red:0.07,green:0.13,blue:0.16).opacity(0.69),
                                          Color(red:0.055,green:0.065,blue:0.105).opacity(0.84)],
                                   startPoint:.topLeading,endPoint:.bottomTrailing))
        .environment(\.colorScheme,.dark)
    }

    private func section(_ title:String,_ entries:[AppleShortcut],pinned:Bool) -> some View {
        VStack(alignment:.leading,spacing:12) {
            HStack(spacing:8) {
                Text(title).font(.headline)
                Text("\(entries.count)").font(.callout.monospacedDigit()).foregroundStyle(.secondary)
                Spacer()
                if library.pins.isEmpty && library.query.isEmpty {
                    Text("Pin shortcuts to keep them at the top.").font(.callout).foregroundStyle(.secondary)
                }
            }
            LazyVGrid(columns:columns,spacing:12) {
                ForEach(entries) { item in
                    ShortcutTile(library:library,item:item,pinned:pinned)
                }
            }
        }
    }
}

private struct ShortcutTile: View {
    @ObservedObject var library: ShortcutLibrary
    let item: AppleShortcut
    let pinned: Bool
    @State private var hover = false
    private var color: Color {
        let colors: [Color] = [.teal,.orange,.indigo,.cyan,.pink,.purple,.mint,.blue]
        return colors[Int(item.id.uuid.0) % colors.count]
    }
    private var symbol: String {
        let name = item.name.lowercased()
        let symbols = [("unlock","lock.open.fill"),("lock","lock.fill"),("light","lightbulb.fill"),
                       ("climate","fan.fill"),("car ","car.fill"),("music","music.note"),("home","house.fill"),
                       ("focus","moon.fill"),("sleep","bed.double.fill"),("photo","photo.fill"),
                       ("message","message.fill"),("weather","cloud.sun.fill"),("coffee","cup.and.saucer.fill")]
        return symbols.first(where:{ name.contains($0.0) })?.1 ?? "square.stack.3d.up.fill"
    }
    var body: some View {
        let busy = library.running.contains(item.id)
        let done = library.completed.contains(item.id)
        HStack(spacing:6) {
            Button {
                Task { await library.run(item) }
            } label: {
                HStack(spacing:11) {
                    ZStack {
                        RoundedRectangle(cornerRadius:11).fill(color.gradient).frame(width:38,height:38)
                        Image(systemName:symbol).foregroundStyle(.white).font(.system(size:17,weight:.medium))
                    }
                    VStack(alignment:.leading,spacing:5) {
                        Text(item.name).font(.system(size:13,weight:.semibold)).lineLimit(2).multilineTextAlignment(.leading)
                        HStack(spacing:5) {
                            if busy { ProgressView().controlSize(.mini) }
                            else { Image(systemName:done ? "checkmark" : "play.fill").font(.system(size:9)) }
                            Text(busy ? "Running" : (done ? "Finished" : (library.failed.contains(item.id) ? "Retry" : "Run")))
                                .font(.caption)
                        }.foregroundStyle(done ? Color.mint : .secondary)
                    }
                    Spacer(minLength:0)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(busy || done).help("Run \(item.name)")
                .accessibilityLabel("Run \(item.name)")
            Button { library.pin(item.id) } label: {
                Image(systemName:pinned ? "pin.fill" : "pin")
                    .foregroundStyle(pinned ? Color.mint : .secondary)
                    .frame(width:26,height:30).contentShape(Rectangle())
            }.buttonStyle(.plain).help(pinned ? "Unpin" : "Pin")
                .accessibilityLabel((pinned ? "Unpin " : "Pin ") + item.name)
        }
        .padding(.leading,14).padding(.trailing,9).frame(height:85)
        .background {
            RoundedRectangle(cornerRadius:17)
                .fill(LinearGradient(colors:[color.opacity(pinned ? 0.24 : 0.13),.white.opacity(0.045)],
                                     startPoint:.topLeading,endPoint:.bottomTrailing))
                .overlay(RoundedRectangle(cornerRadius:17).fill(.white.opacity(hover ? 0.07 : 0)))
                .overlay(RoundedRectangle(cornerRadius:17).stroke(.white.opacity(hover ? 0.24 : 0.1)))
        }.onHover { hover = $0 }
    }
}
