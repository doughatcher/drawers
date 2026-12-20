import SwiftUI
import Observation

enum Favorite: String, CaseIterable, Identifiable, Sendable {
    case maps = "Maps", photos = "Photos", calendar = "Calendar", notes = "Notes"
    case files = "Files", music = "Music", books = "Books", weather = "Weather"
    var id: String { rawValue }
    var scheme: String {
        switch self {
        case .maps: "maps"
        case .photos: "photos-redirect"
        case .calendar: "calshow"
        case .notes: "mobilenotes"
        case .files: "shareddocuments"
        case .music: "music"
        case .books: "ibooks"
        case .weather: "weather"
        }
    }
    var icon: String {
        switch self {
        case .maps: "map.fill"
        case .photos: "camera.macro"
        case .calendar: "calendar"
        case .notes: "note.text"
        case .files: "folder.fill"
        case .music: "music.note"
        case .books: "book.fill"
        case .weather: "cloud.sun.fill"
        }
    }
    var color: Color {
        switch self {
        case .maps: .green
        case .photos: .pink
        case .calendar: .red
        case .notes: .yellow
        case .files: .blue
        case .music: .pink
        case .books: .orange
        case .weather: .blue
        }
    }
}

@MainActor @Observable
final class Launcher {
    static let shared = Launcher()
    var review: Control?
    var problem: String?
    var showHelp = false
    var carRequested=false
    func openCar(){review=nil;showHelp=false;carRequested=true}
    func launchChat(dot:Bool){
        let link=URL(string:dot ? "codex://dots" : "codex://threads/new")!
        UIApplication.shared.open(link){ok in
            if !ok {UIApplication.shared.open(URL(string:dot ? "https://chatgpt.com/" : "https://chatgpt.com/codex")!)}
        }
    }

    func select(_ id: String) {
        if let command = Control(rawValue: id) {
            showHelp = false
            review = command
        } else if let app = Favorite(rawValue: id), let url = URL(string: app.scheme + "://") {
            UIApplication.shared.open(url) { [weak self] ok in
                if !ok { self?.problem = "The \(app.rawValue) app didn’t accept its launch link on this device." }
            }
        }
    }

    // The only call site is the confirmation button in the foreground phone app.
    func runConfirmed(_ command: Control) {
        guard review == command else { return }
        review = nil
        UIApplication.shared.open(command.shortcutURL) { [weak self] ok in
            if !ok { self?.problem = "Unable to open Apple Shortcuts on this device." }
        }
    }
}

struct PocketDrawer: View {
    @State private var launcher = Launcher.shared
    @StateObject private var home=HomeRemote()
    @State private var door=false
    @State private var living=false
    @ObservedObject private var parking=Parking.shared
    @State private var car = false
    @State private var appeared = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase

    var body: some View {
        #if compiler(>=6.4)
        if #available(iOS 27.1, *), UIDevice.current.userInterfaceIdiom == .phone {
            drawer.toolbarVerticalBehavior(.disabled)
        } else {
            drawer
        }
        #else
        drawer
        #endif
    }

    private var drawer: some View {
        ZStack {
            Dusk()
            GeometryReader { proxy in
                let wide = proxy.size.width >= 626
                let tight = proxy.size.height < 390
                ScrollView {
                    VStack(spacing: 14) {
                        if !tight {
                            HStack {
                                Label("Drawers", systemImage: "rectangle.stack.fill")
                                    .font(.title2.weight(.semibold))
                                Spacer()
                                assistants
                                help
                            }.foregroundStyle(.white).shadow(color:.black.opacity(0.26), radius: 6, y: 1)
                            .padding(.horizontal, 9)
                        }
                        if wide {
                            HStack(spacing: 14) {
                                surface {
                                    FavoritesGrid(snippet:false)
                                    SceneRow(controls: Control.lighting)
                                    SceneRow(controls: Control.desk)
                                }
                                surface {
                                    vehicle(back:nil)
                                }
                            }
                        } else {
                            surface {
                                if car {
                                    vehicle(back:{ toggle(false) })
                                        .transition(.opacity.combined(with:.scale(scale: 0.96, anchor:.bottomLeading)))
                                } else {
                                    FavoritesPanel(snippet:false, showCar:{ toggle(true) })
                                        .transition(.opacity)
                                }
                            }
                        }
                        HStack(spacing:12) {
                            Button {door=true} label:{
                                Label("Front Door",systemImage:"door.left.hand.closed")
                                    .frame(maxWidth:.infinity,minHeight:35)
                            }.accessibilityIdentifier("frontDoor")
                            Button {living=true} label:{
                                Label("Living Room",systemImage:"tv")
                                    .frame(maxWidth:.infinity,minHeight:35)
                            }.accessibilityIdentifier("livingRoom")
                        }.buttonStyle(.glass).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                        if !home.message.isEmpty && !living {
                            Text(home.message).font(.footnote.weight(.medium)).multilineTextAlignment(.center)
                                .padding(10).glassEffect()
                        }
                        if tight { HStack {assistants;help} }
                    }
                    .frame(maxWidth: wide ? 790 : 398)
                    .scaleEffect(appeared || reduceMotion ? 1 : 0.9, anchor: .bottom)
                    .opacity(appeared || reduceMotion ? 1 : 0)
                    .offset(y: appeared || reduceMotion ? 0 : 32)
                    .frame(maxWidth:.infinity, minHeight:max(0,proxy.size.height - 36),
                           alignment: wide || tight ? .center : .bottom)
                    .padding(.horizontal, wide ? 10 : 15).padding(.vertical,18)
                }.scrollBounceBehavior(.basedOnSize)
            }
        }
        .onAppear { reveal() }
        .task(id:phase) {
            guard phase == .active else {return}
            while !Task.isCancelled {
                MusicSignal.sync()
                do {try await Task.sleep(for:.seconds(60))} catch {return}
            }
        }
        .onChange(of:launcher.carRequested,initial:true){_,needed in
            if needed {
                home.review=nil;door=false;living=false;car=true;launcher.carRequested=false
            }
        }
        .onOpenURL {url in if url.absoluteString=="drawers-start://tucson" {launcher.openCar()} }
        .task(id:phase) {
            if phase == .active {await parking.inspect();await home.connect()} else {home.pause()}
        }
        .sheet(isPresented:$door) {
            NavigationStack {
                MobileEntrance(home:home).padding(.horizontal).buttonStyle(.bordered).controlSize(.large)
                    .toolbar { Button("Done"){door=false} }
            }.presentationDetents([.medium,.large])
        }
        .sheet(isPresented:$living) {
            NavigationStack {
                VStack(spacing:22) {
                    Label(home.summary,systemImage:"house.fill").foregroundStyle(.secondary)
                    ForEach(home.room) {tile in RemoteTile(home:home,tile:tile)}
                    if home.room.isEmpty {Text("Connect to your home network and check that the desktop is online.").font(.subheadline)}
                    if !home.message.isEmpty {Text(home.message).font(.footnote)}
                }.multilineTextAlignment(.center).padding(22).navigationTitle("Living Room")
                    .toolbar {Button("Done"){living=false}}
                    .sheet(item:$home.review) {HomeReview(home:home,action:$0).presentationDetents([.medium,.large])}
            }.presentationDetents([.medium,.large]).preferredColorScheme(.dark)
        }
        .sheet(item:Binding(get:{living ? nil : home.review},set:{if !living {home.review=$0}})) {
            HomeReview(home:home,action:$0).presentationDetents([.medium,.large])
        }
        .onChange(of: phase) { _, new in
            if new == .background { appeared = false }
            if new == .active { reveal() }
        }
        .onOpenURL { url in
            if let command = Control.reviewing(url) { launcher.select(command.id) }
        }
        .onContinueUserActivity(Control.activity) { activity in
            if let name = activity.userInfo?["control"] as? String, let command = Control(rawValue:name) {
                launcher.select(command.id)
            }
        }
        .sheet(item: $launcher.review) { command in
            ReviewSheet(command:command, launcher:launcher)
                .presentationDetents([.height(370), .large]).presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $launcher.showHelp) {
            SetupView().presentationDetents([.medium, .large])
        }
        .alert("Couldn’t open app", isPresented: Binding(get: { launcher.problem != nil },
                                                      set: { if !$0 { launcher.problem = nil } })) {
            Button("OK", role: .cancel) { }
        } message: { Text(launcher.problem ?? "") }
    }

    private var assistants:some View {
        HStack(spacing:8) {
            Button {launcher.launchChat(dot:true)} label:{Label("Dot",systemImage:"circle.inset.filled")}
            Button {launcher.launchChat(dot:false)} label:{Label("Codex",systemImage:"chevron.left.forwardslash.chevron.right")}
        }.font(.caption.weight(.semibold)).buttonStyle(.glass).lineLimit(1).minimumScaleFactor(0.72)
    }
    @ViewBuilder private func vehicle(back:(()->Void)?) -> some View {
        if home.car.isEmpty {
            CarPanel(snippet:false,back:back)
        } else {
            VStack(spacing:10) {
                HStack {
                    if let back {Button(action:back){Image(systemName:"chevron.left")}.accessibilityIdentifier("back")}
                    Text("Tucson").font(.title3.bold())
                    Spacer()
                    Button {launcher.select(Control.find.id)} label:{Label("Find",systemImage:"location.fill")}.font(.caption)
                }.buttonStyle(.glass)
                Tucson().frame(height:86)
                HStack {
                    Text(home.caption)
                    Spacer()
                    Button {Task {await home.refresh(manual:true)}} label:{
                        HStack {
                            if let date=home.snapshot?.status?.date { Text(date,style:.relative);Text("ago") }
                            Image(systemName:"arrow.clockwise")
                        }.padding(.vertical,8)
                    }.accessibilityLabel("Check status")
                }.font(.caption).lineLimit(1).minimumScaleFactor(0.75)
                LazyVGrid(columns:[.init(.flexible()),.init(.flexible())],spacing:8){
                    ForEach(home.car){RemoteTile(home:home,tile:$0)}
                }
            }
        }
        HStack {
            if parking.armed {
                Button("Cancel reminder"){parking.cancel()}
            } else {
                Button {parking.arm()} label:{Label("Remind me when I walk away",systemImage:"figure.walk")}
            }
        }.font(.caption.weight(.medium)).buttonStyle(.glass).disabled(parking.busy)
            .accessibilityIdentifier("parkingReminder")
        if !parking.note.isEmpty {Text(parking.note).font(.caption).foregroundStyle(.secondary)}
    }

    private var help: some View {
        Button { launcher.showHelp = true } label: {
            Image(systemName:"info.circle").font(.title3).frame(width: 36, height: 36)
        }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel("Set up Drawers")
    }

    private func reveal() {
        withAnimation(reduceMotion ? nil : .smooth(duration:0.32)) { appeared = true }
    }

    private func toggle(_ value: Bool) {
        withAnimation(reduceMotion ? nil : .snappy(duration:0.28)) { car = value }
    }

    private func surface<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 12, content:content)
            .padding(15).frame(maxWidth:.infinity, minHeight:314)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius:36, style:.continuous))
    }
}

private struct ReviewSheet: View {
    let command: Control
    let launcher: Launcher
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if Control.car.contains(command) {
                    Tucson().frame(height:88)
                } else {
                    Image(systemName:command.symbol).font(.system(size:54))
                        .foregroundStyle(command.tint).frame(height:88)
                }
                Text(command.shortcut).font(.title2.bold())
                Text("Run this shortcut on your iPhone? This can control your \(Control.car.contains(command) ? "vehicle" : Control.desk.contains(command) ? "desktop" : "lights").")
                    .foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button { launcher.runConfirmed(command) } label: {
                    Label("Run Shortcut", systemImage:"play.fill").frame(maxWidth:.infinity)
                }.buttonStyle(.glassProminent).controlSize(.large)
                Button("Cancel",role:.cancel) { dismiss() }.frame(minHeight:44)
            }.padding(.horizontal,26).padding(.top,30)
        }.scrollBounceBehavior(.basedOnSize)
    }
}

private struct SetupView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("From your Dock") {
                    Text("In Shortcuts, make a shortcut with the Show Start Drawer action. Add it to your Home Screen and drag its icon into the Dock. The system presents the panel at the top.")
                }
                MusicPreference()
                Section("From another screen") {
                    Text("At home, the Tucson and Living Room controls connect directly. If the home service is unavailable, the shortcut panel asks before opening Shortcuts. The Watch can send shortcut reviews here using Handoff. Front Door requires Apple Home permission.")
                }
                Section("Matching shortcut names") {
                    ForEach(Control.allCases) { control in
                        Label(control.shortcut, systemImage:control.symbol)
                    }
                }
            }.navigationTitle("Set up Drawers").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Done") { dismiss() } }
        }
    }
}
