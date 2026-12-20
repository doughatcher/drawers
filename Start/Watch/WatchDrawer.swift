import SwiftUI
import WatchKit
import AppIntents
import EventKit

enum WatchPage:Int {case launch,car,room,music,lighting,desk}
@MainActor final class WatchNavigation:ObservableObject {
    static let shared=WatchNavigation()
    @Published var page:WatchPage = .launch
}
struct ShowWatchCar:AppIntent {
    static let title:LocalizedStringResource="Show Tucson Controls"
    static var supportedModes:IntentModes {.foreground(.immediate)}
    @MainActor func perform() async throws -> some IntentResult {
        WatchNavigation.shared.page = .car
        return .result()
    }
}

struct WatchDrawer: View {
    @State private var selection: Control?
    @StateObject private var home=HomeRemote()
    @Environment(\.scenePhase) private var phase
    @State private var door=false
    @State private var status=false
    @ObservedObject private var parking=Parking.shared
    @ObservedObject private var nav=WatchNavigation.shared
    var body: some View {
        TabView(selection:$nav.page) {
            launch.tag(WatchPage.launch)
            Group {if home.car.isEmpty {car} else {directCar}}.tag(WatchPage.car)
            ScrollView {
                VStack(spacing:6) {
                    Button {door=true} label:{ Label("Front Door",systemImage:"door.left.hand.closed") }
                        .tint(.mint).accessibilityIdentifier("frontDoor")
                    ForEach(home.room){ RemoteTile(home:home,tile:$0) }
                    if home.room.isEmpty {Text(home.summary).foregroundStyle(.secondary)}
                    if !home.message.isEmpty {Text(home.message).foregroundStyle(.secondary)}
                    Button("Status"){status=true}
                    FaceCalendarPreference()
                }.font(.footnote).multilineTextAlignment(.center)
            }.containerBackground(Color.cyan.opacity(0.12),for:.tabView).tag(WatchPage.room)
            VStack(spacing:4) {
                NowPlayingView().frame(maxWidth:.infinity,maxHeight:.infinity)
                Link("Open Music",destination:URL(string:"https://music.apple.com/")!)
                    .font(.footnote).tint(.pink)
            }.containerBackground(Color.pink.opacity(0.12),for:.tabView).tag(WatchPage.music)
            scenes("Lighting", symbol: "lamp.floor.fill", controls: Control.lighting).tag(WatchPage.lighting)
            scenes("Desktop", symbol: "desktopcomputer", controls: Control.desk).tag(WatchPage.desk)
        }
        .tabViewStyle(.verticalPage)
        .onOpenURL {url in
            guard url.absoluteString=="drawers-watch://launch" else {return}
            selection=nil;home.review=nil;door=false;status=false;nav.page = .launch
        }
        .task(id:phase) {
            if phase == .active {await parking.inspect();await home.connect()} else {home.pause()}
        }
        .sheet(item:$home.review) {HomeReview(home:home,action:$0)}
        .sheet(isPresented:$door) {NavigationStack {MobileEntrance(home:home)}}
        .sheet(isPresented:$status){
            ScrollView {
                VStack(spacing:9){
                    Text("Tucson").font(.headline)
                    Text(home.caption).font(.footnote)
                    if let date=home.snapshot?.status?.date {Text("\(date,style:.relative) ago")}
                    if !home.message.isEmpty {Text(home.message).font(.footnote)}
                    if home.ready {Button("Check status"){Task {await home.refresh(manual:true)}}}
                    if parking.armed {
                        Button("Cancel reminder"){parking.cancel()}
                    } else {
                        Button("Parked here"){parking.arm()}.disabled(parking.busy)
                    }
                    if !parking.note.isEmpty {Text(parking.note).font(.footnote)}
                    Button("Find via iPhone"){status=false;selection = .find}.font(.footnote)
                }.multilineTextAlignment(.center)
            }
        }
        .sheet(item: $selection) { action in
            VStack(spacing: 7) {
                Image(systemName: action.symbol).font(.title2).foregroundStyle(action.tint)
                Text(action.shortcut).font(.headline)
                Text("Open Drawers in the iPhone app switcher using Handoff to review this shortcut.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            .userActivity(Control.activity) { activity in
                activity.title = "Review \(action.shortcut)"
                activity.isEligibleForHandoff = true
                activity.isEligibleForSearch = false
                activity.userInfo = ["control": action.rawValue]
            }
        }
    }

    private var launch:some View {
        GeometryReader {proxy in
            let d=min(54,max(38,min((proxy.size.width-34)/3,(proxy.size.height-17)/2.78)))
            VStack(spacing:-d*0.11) {
                HStack(spacing:6) {
                    orb("Front Door","door.left.hand.closed",.mint,d){door=true}
                    orb("Lighting","lightbulb.fill",.orange,d){nav.page = .lighting}
                }
                HStack(spacing:5) {
                    orb("Living Room","tv.fill",.indigo,d){nav.page = .room}
                    orb("Tucson","car.side.fill",.cyan,d*1.13){nav.page = .car}
                    orb("Music","music.note",.pink,d){nav.page = .music}
                }
                HStack(spacing:6) {
                    orb("Desktop","desktopcomputer",.blue,d){nav.page = .desk}
                    orb("Review car lock","lock.fill",.teal,d){
                        if home.car.contains(.lock) {Task {await home.prepare(.lock)}} else {nav.page = .car}
                    }
                }
            }.frame(width:proxy.size.width,height:proxy.size.height)
        }
        .containerBackground(LinearGradient(colors:[.indigo.opacity(0.25),.black], startPoint:.topLeading,endPoint:.bottom),for:.tabView)
    }
    private func orb(_ title:String,_ symbol:String,_ color:Color,_ diameter:CGFloat,_ tap:@escaping()->Void)->some View {
        Button(action:tap) {
            Image(systemName:symbol).font(.system(size:diameter*0.43,weight:.semibold))
                .foregroundStyle(.white).shadow(color:.black.opacity(0.25),radius:2,y:1)
                .frame(width:diameter,height:diameter)
                .background(LinearGradient(colors:[color,color.opacity(0.48)],startPoint:.topLeading,endPoint:.bottomTrailing),in:Circle())
                .overlay(Circle().strokeBorder(.white.opacity(0.21),lineWidth:0.7))
                .contentShape(Circle())
        }.buttonStyle(.plain).accessibilityLabel(title).accessibilityIdentifier("launch-"+title)
    }
    private var directCar: some View {
        GeometryReader {geo in
            VStack(spacing:4){
                Button {status=true} label:{
                    VStack(spacing:1){
                        HStack {Text("Tucson").font(.headline);Image(systemName:"chevron.right").font(.caption2);Spacer()}
                        Tucson().frame(height:max(26,geo.size.height-143))
                        Text(home.message.isEmpty ? home.caption : home.message).font(.system(size:12,weight:.medium))
                            .lineLimit(1).minimumScaleFactor(0.68).foregroundStyle(.secondary)
                    }.frame(maxWidth:.infinity).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("vehicleStatus")
                LazyVGrid(columns:[.init(.flexible(),spacing:4),.init(.flexible())],spacing:4) {
                    ForEach(home.car){RemoteTile(home:home,tile:$0)}
                }
            }.padding(.horizontal,7).padding(.bottom,13)
                .frame(width:geo.size.width,height:geo.size.height)
        }
        .ignoresSafeArea(.container,edges:.bottom)
        .containerBackground(LinearGradient(colors:[Color(red:0.13,green:0.24,blue:0.37),.black],startPoint:.top,endPoint:.bottom),for:.tabView)
    }

    private var car: some View {
        GeometryReader { geo in
            VStack(spacing: 4) {
                Text("Tucson").font(.headline).frame(maxWidth: .infinity, alignment: .leading)
                Tucson().frame(maxWidth: .infinity, maxHeight: max(36, geo.size.height - 121))
                ForEach([Array(Control.car.prefix(2)), Array(Control.car.suffix(2))], id:\.self) { row in
                    HStack(spacing: 5) {
                        ForEach(row) { action in
                            Button { selection = action } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: action.symbol).foregroundStyle(action.tint)
                                    Text(action.title)
                                }
                                .font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity, minHeight: 41)
                                .background(.white.opacity(0.13), in: Capsule())
                            }.buttonStyle(.plain).accessibilityIdentifier(action.id)
                        }
                    }
                }
            }
            .padding(.horizontal, 7).padding(.bottom, 13).frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea(.container, edges: .bottom)
        .containerBackground(LinearGradient(colors: [Color(red:0.13,green:0.24,blue:0.37),.black],
                                              startPoint:.top,endPoint:.bottom), for: .tabView)
    }

    private func scenes(_ name: String, symbol: String, controls: [Control]) -> some View {
        VStack(spacing: 6) {
            Label(name, systemImage: symbol).font(.headline).padding(.bottom, 2)
            ForEach(controls) { action in
                Button { selection = action } label: {
                    Label(action.shortcut, systemImage: action.symbol).font(.footnote)
                        .lineLimit(1).minimumScaleFactor(0.75)
                }.tint(action.tint)
            }
        }.padding(.horizontal, 5)
        .containerBackground(LinearGradient(colors: [controls[0].tint.opacity(0.24),.black],
                                              startPoint:.top,endPoint:.bottom), for: .tabView)
    }
}

private struct FaceCalendarPreference:View {
    @State private var enabled=FaceSignal.read("calendar")==1 && EKEventStore.authorizationStatus(for:.event) == .fullAccess
    @State private var error=""
    var body:some View {
        VStack {
            Button(enabled ? "Hide schedule" : "Time on face") {
                Task { @MainActor in
                    error=""
                    let desired = !enabled
                    if desired {
                        guard (try? await EKEventStore().requestFullAccessToEvents()) == true else {
                            error="Allow Calendar access to show your next event time."
                            return
                        }
                    }
                    if FaceSignal.save(desired ? 1 : 0,"calendar") {enabled=desired}
                    else {error="Unlock the Watch and try again."}
                }
            }
            Text(error.isEmpty ? "Show the next event time on your Drawers complication." : error)
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
}
