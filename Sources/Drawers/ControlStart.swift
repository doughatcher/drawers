import AppKit
import SwiftUI

@MainActor final class ControlNavigation:ObservableObject {
    @Published var active=false
    @Published var library=false
}

struct ControlStart:View {
    @ObservedObject var library:ShortcutLibrary
    let search:NSSearchField
    @ObservedObject var navigation:ControlNavigation
    @StateObject private var home=HomeRemote()
    @State private var camera=false
    @State private var picture:NSImage?
    private var live:Bool {navigation.active && !navigation.library}
    var body:some View {
        Group {
            if navigation.library {
                VStack(spacing:0) {
                    HStack {
                        Button {navigation.library=false} label:{Label("Controls",systemImage:"chevron.left")}
                            .buttonStyle(.glass)
                        Spacer()
                    }.padding(.horizontal,18).padding(.top,10)
                    ShortcutShelf(library:library,search:search)
                }
            } else {
                GeometryReader {geo in
                    ZStack {
                        LinearGradient(colors:[Color(red:0.13,green:0.19,blue:0.31),Color(red:0.055,green:0.07,blue:0.12)],
                                       startPoint:.topLeading,endPoint:.bottomTrailing)
                        ScrollView {
                            VStack(alignment:.leading,spacing:18){
                                HStack(spacing:14) {
                                    Text("Controls").font(.system(size:27,weight:.semibold))
                                    Spacer()
                                    Circle().fill(home.ready ? Color.mint : .orange).frame(width:7,height:7)
                                    Text(home.summary).font(.subheadline).foregroundStyle(.secondary)
                                    Button {show(.all)} label:{Label("All Shortcuts",systemImage:"square.grid.2x2.fill")}
                                        .buttonStyle(.glass).controlSize(.large)
                                }
                                let wide=geo.size.width>855
                                let layout=wide ? AnyLayout(HStackLayout(alignment:.top,spacing:18)) : AnyLayout(VStackLayout(spacing:16))
                                layout {
                                    vehicle
                                    VStack(spacing:16){room;apps}.frame(maxWidth:wide ? 360:.infinity)
                                }
                                if !home.message.isEmpty {Text(home.message).font(.title3).foregroundStyle(.secondary)}
                            }.frame(maxWidth:1160).padding(25).frame(maxWidth:.infinity)
                        }.disabled(home.review != nil || camera)
                        if let pending=home.review {
                            Color.black.opacity(0.5)
                            HomeReview(home:home,action:pending).frame(width:372,height:min(275,geo.size.height-14))
                                .background(.regularMaterial,in:.rect(cornerRadius:24))
                                .onExitCommand {home.review=nil}
                        }
                        if camera {
                            Color.black.opacity(0.82)
                            VStack {
                                if let picture {Image(nsImage:picture).resizable().scaledToFit().clipShape(.rect(cornerRadius:24))}
                                else {ProgressView("Opening Nest Doorbell…")}
                                Button("Stop video"){camera=false}.buttonStyle(.glass).keyboardShortcut(.cancelAction)
                            }.padding(22)
                        }
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme,.dark)
        .preferredColorScheme(.dark)
        .task(id:live) {
            if live {await home.connect()} else {camera=false;picture=nil;home.pause()}
        }
        .task(id:camera) {
            guard camera,live,let client=home.client else {picture=nil;return}
            let end=Date().addingTimeInterval(120)
            do {
                while Date()<end && live && camera && !Task.isCancelled {
                    let data=try await client.doorbellFrame()
                    guard !Task.isCancelled,camera,live else {return}
                    guard let decoded=NSImage(data:data) else {throw ConnectionError.unavailable}
                    picture=decoded
                    try await Task.sleep(for:.milliseconds(210))
                }
            } catch {
                if !Task.isCancelled {home.message="Nest Doorbell unavailable. Check the connection in Home Assistant."}
            }
            if !Task.isCancelled {camera=false;picture=nil}
        }
    }
    private var vehicle:some View {
        VStack(alignment:.leading,spacing:15) {
            TucsonBanner(height:222)
            HStack {
                Text(home.caption).font(.headline)
                Spacer()
                if let time=home.snapshot?.status?.date {Text("\(time,style:.relative) ago").foregroundStyle(.secondary)}
                Button {Task {await home.refresh(manual:true)}}label:{Image(systemName:"arrow.clockwise")}
                    .buttonStyle(.glass).disabled(!home.ready).help("Check vehicle status")
            }
            if home.car.isEmpty {Button("Tucson shortcuts"){show(.car)}.buttonStyle(.glass)}
            else {LazyVGrid(columns:[.init(.adaptive(minimum:110))],spacing:9) {
                ForEach(home.car){RemoteTile(home:home,tile:$0)}
            }}
        }.padding(16).frame(maxWidth:.infinity)
            .background(.white.opacity(0.065),in:.rect(cornerRadius:28))
            .glassEffect(.regular,in:.rect(cornerRadius:28))
    }
    private var room:some View {
        VStack(alignment:.leading,spacing:12) {
            Text("Living Room").font(.title2.bold())
            if !home.room.isEmpty {HStack {ForEach(home.room){RemoteTile(home:home,tile:$0)}}}
            else {Text("TV inputs offline").foregroundStyle(.secondary)}
            HStack {
                tile("Front Door","door.left.hand.closed",.mint){launch("com.apple.Home")}
                tile("Doorbell","video.doorbell.fill",.cyan){if home.ready {camera=true}else{home.message="Connect to your home service first."}}
                tile("Lighting","lightbulb.fill",.orange){show(.lights)}
            }
        }.padding(17).background(.white.opacity(0.065),in:.rect(cornerRadius:27))
            .glassEffect(.regular,in:.rect(cornerRadius:27))
    }
    private var apps:some View {
        VStack(alignment:.leading,spacing:10) {
            Text("Quick Launch").font(.title2.bold())
            HStack {
                tile("Dot","circle.inset.filled",.mint){chat("codex://dots")}
                tile("Codex","chevron.left.forwardslash.chevron.right",.cyan){chat("codex://threads/new")}
                tile("Music","music.note",.pink){launch("com.apple.Music")}
                tile("Desktop","desktopcomputer",.indigo){show(.desktop)}
            }
        }.padding(17).background(.white.opacity(0.065),in:.rect(cornerRadius:27))
            .glassEffect(.regular,in:.rect(cornerRadius:27))
    }
    private func tile(_ name:String,_ icon:String,_ color:Color,_ tap:@escaping()->Void)->some View {
        Button(action:tap){
            VStack(spacing:6) {
                Image(systemName:icon).font(.system(size:20,weight:.medium)).frame(width:44,height:44)
                    .foregroundStyle(.white).background(color.gradient,in:Circle())
                Text(name).lineLimit(1).minimumScaleFactor(0.8)
            }.frame(maxWidth:.infinity).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func show(_ group:ShortcutGroup){
        library.select(group)
        navigation.library=true
        DispatchQueue.main.async {search.window?.makeFirstResponder(search)}
    }
    private func launch(_ bundle:String){
        guard let url=NSWorkspace.shared.urlForApplication(withBundleIdentifier:bundle) else {home.message="App not installed.";return}
        NSWorkspace.shared.open(url)
    }
    private func chat(_ path:String){
        guard let app=NSWorkspace.shared.urlForApplication(withBundleIdentifier:AppChoice.codex.id),
              let url=URL(string:path) else {home.message="ChatGPT isn’t installed.";return}
        NSWorkspace.shared.open([url],withApplicationAt:app,configuration:NSWorkspace.OpenConfiguration())
    }
}
