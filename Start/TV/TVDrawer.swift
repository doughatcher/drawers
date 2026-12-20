import SwiftUI

private struct Selection: Identifiable {
    let id = UUID()
    let tile: Tile
    let review: Review
}

struct TVDrawer: View {
    @Environment(\.scenePhase) private var phase
    @State private var client: BridgeClient?
    @State private var snapshot: DrawerSnapshot?
    @State private var review: Selection?
    @State private var playing = false
    @State private var entrance=false
    @State private var destination:String?
    @State private var loading = false
    @State private var busy = false
    @State private var online = false
    @State private var message = "Connecting to home…"
    @State private var result = ""
    @FocusState private var focus: Tile?
    @State private var recent: Tile?
    @State private var vehicleRequest: VehicleRequest?
    @State private var updateGeneration=0
    private var fixture: Bool {
        #if DEBUG && targetEnvironment(simulator)
        return CommandLine.arguments.contains("-fixture")
        #else
        return false
        #endif
    }

    var body: some View {
        ZStack {
            Dusk()
            LinearGradient(colors:[.black.opacity(0.25),.black.opacity(0.07),.black.opacity(0.62)],
                           startPoint:.top,endPoint:.bottom).ignoresSafeArea()
            VStack(alignment:.leading,spacing:32) {
                HStack(spacing:18) {
                    Image(systemName:"rectangle.stack.fill")
                    Text(snapshot?.title ?? "Drawers").font(.system(size:50,weight:.semibold))
                    Spacer()
                    Circle().fill(online ? Color.mint : .orange).frame(width:14,height:14)
                    Text(message).font(.system(size:26,weight:.medium)).lineLimit(1)
                    Text(Date(),style:.time).font(.system(size:34,weight:.medium)).padding(.leading,20)
                }.shadow(radius:10)
                HStack(spacing:42) {
                    vehicle.frame(maxWidth:.infinity,maxHeight:.infinity)
                        .glassEffect(.regular, in:RoundedRectangle(cornerRadius:56))
                    VStack(spacing:30) {
                        if let data = snapshot {
                            let groups=roomGroups(data.groups)
                            if groups.count <= 2 && groups.allSatisfy({$0.items.count<=3}) {
                                ForEach(groups.indices,id:\.self) { i in section(groups[i]) }
                            } else {
                                ScrollView {
                                    VStack(spacing:30) {
                                        ForEach(groups.indices,id:\.self) { i in section(groups[i]) }
                                    }
                                }.scrollClipDisabled()
                            }
                        } else {
                            VStack(alignment:.leading,spacing:30) {
                                Text("Home connection").font(.system(size:42,weight:.semibold))
                                Text(message).font(.system(size:30)).foregroundStyle(.secondary)
                                if let client { Text("TV  ·  "+client.shortID).font(.body.monospaced()) }
                                HStack(spacing:24){card(.entrance);card(.refresh)}
                            }.padding(46).glassEffect(.regular,in:RoundedRectangle(cornerRadius:46))
                        }
                    }.frame(width:626)
                }.frame(height:682)
                Text(result.isEmpty ? hint : result).font(.system(size:26,weight:.medium))
                    .frame(maxWidth:.infinity).lineLimit(1).minimumScaleFactor(0.8)
                    .foregroundStyle(.white.opacity(0.89)).accessibilityIdentifier("feedback")
            }.padding(.horizontal,24).foregroundStyle(.white)
        }
        .preferredColorScheme(.dark)
        .onOpenURL { url in
            guard url.scheme=="drawers-room",url.host=="open",
                  url.query==nil,url.fragment==nil,
                  ["/entrance","/tucson","/living","/game"].contains(url.path) else {return}
            review=nil
            destination=String(url.path.dropFirst())
            navigate()
        }
        .task(id:phase) {
            guard phase == .active else { review=nil; return }
            if client==nil { client=try? BridgeClient() }
            if fixture && CommandLine.arguments.contains("-entrance") {entrance=true}
            while !Task.isCancelled {
                if !playing && !entrance && !busy && review==nil { await refresh() }
                do {try await Task.sleep(for:.seconds(vehicleRequest?.pending==true ? 2 : 5))} catch { return }
            }
        }
        .sheet(item:$review,onDismiss:{focus=recent}) { selection in
            ReviewCard(tile:selection.tile,title:selection.review.title) {
                review=nil
                guard phase == .active && !busy else { return }
                busy=true
                Task { await submit(selection) }
            }
        }
        .fullScreenCover(isPresented:$entrance,onDismiss:{focus = .entrance;navigate()}) {
            EntranceView(client:client,fixture:fixture)
        }
        .fullScreenCover(isPresented:$playing,onDismiss:{focus = .game;navigate()}) {
            GameView(client:client)
        }
    }

    private func roomGroups(_ groups:[DrawerSnapshot.Group])->[DrawerSnapshot.Group] {
        var output=groups
        if let i=output.firstIndex(where:{$0.items.contains(.refresh) && $0.items.count<3}) {
            let g=output[i]
            output[i] = .init(title:g.title=="Together" ? "At Home" : g.title,items:[.entrance]+g.items)
        } else {output.insert(.init(title:"At Home",items:[.entrance]),at:0)}
        return output
    }

    private func navigate(){
        guard let target=destination else {return}
        if entrance && target != "entrance" {entrance=false;return}
        if playing && target != "game" {playing=false;return}
        if target=="entrance" {
            if client==nil && !fixture {client=try? BridgeClient()}
            destination=nil
            entrance=true
            return
        }
        guard let data=snapshot else {return}
        destination=nil
        let options=data.groups.flatMap(\.items)
        switch target {
        case "tucson": focus=data.car.first ?? .refresh
        case "living": focus=options.first(where:{[.steam,.nintendo,.hdmi1,.tvOff].contains($0)}) ?? .refresh
        case "game" where options.contains(.game): playing=true
        default: focus = .refresh
        }
    }

    private var hint: String {
        if snapshot?.previous==true { return "Showing the last working layout" }
        if !online { return "Select Status to reconnect" }
        if snapshot?.car.isEmpty==true { return "Vehicle status only   ·   Commands are unavailable" }
        switch focus {
        case .entrance: return "Check the front door or open the doorbell camera"
        case .steam: return "Pause Apple TV and switch to Steam on HDMI 2"
        case .nintendo: return "Pause Apple TV and switch to Nintendo Switch on HDMI 3"
        case .hdmi1: return "Return to Apple TV on HDMI 1"
        case .tvOff: return "Pause playback and turn off the living room TV"
        case .game: return "Play together with the remote and a web browser"
        case .refresh: return "Check Bluelink for a newer vehicle reading"
        case .warm: return "Warm the cabin to 74°F for 5 minutes"
        case .cool: return "Cool the cabin to 68°F for 5 minutes"
        default: return "Select an action to review it here"
        }
    }

    private var vehicle: some View {
        VStack(alignment:.leading,spacing:12) {
            HStack {
                Text("Tucson").font(.system(size:64,weight:.semibold))
                Spacer()
                if let date=snapshot?.status?.date {
                    HStack(spacing:6){Text("Updated");Text(date,style:.relative);Text("ago")}
                        .font(.system(size:23,weight:.medium)).foregroundStyle(.secondary)
                }
            }
            HStack(spacing:14) {
                if let request=vehicleRequest {
                    if request.pending {ProgressView().controlSize(.small)}
                    Text(!online && request.pending ? "Connection lost. Checking again…" : request.message)
                        .lineLimit(1).minimumScaleFactor(0.72).accessibilityIdentifier("vehicleResult")
                } else {
                    Text("2025   •   Hampton Grey")
                }
            }.font(.system(size:27,weight:.medium)).foregroundStyle(.secondary).frame(height:38)
            Tucson().frame(maxWidth:.infinity,maxHeight:.infinity)
            if let state=snapshot?.status {
                HStack(spacing:24){
                    Label(state.lock=="locked" ? "Locked" : state.lock=="unlocked" ? "Unlocked" : "Lock —",
                          systemImage:state.lock=="locked" ? "lock.fill":"lock.open")
                    Label("Climate "+value(state.climate),systemImage:"fan")
                    Label("Engine "+value(state.engine),systemImage:"engine.combustion")
                }
                .lineLimit(1).minimumScaleFactor(0.8).font(.system(size:25,weight:.medium))
                .foregroundStyle(.white.opacity(0.92)).frame(maxWidth:.infinity).padding(.bottom,16)
            } else {
                Text("No vehicle reading").foregroundStyle(.secondary).font(.system(size:26))
                    .frame(maxWidth:.infinity).padding(.bottom,12)
            }
            if let data=snapshot,!data.car.isEmpty {
                HStack(spacing:24) {ForEach(data.car){card($0)}}
            }
        }.padding(48)
    }
    private func value(_ s:String) -> String { ["on","off"].contains(s) ? s : "—" }

    @ViewBuilder private func section(_ group:DrawerSnapshot.Group) -> some View {
        let columns = group.items.count == 3 || group.items.count >= 5 ? 3 : 2
        VStack(alignment:.leading,spacing:26){
            Text(group.title).font(.system(size:42,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.72)
            ForEach(0..<((group.items.count+columns-1)/columns),id:\.self) { row in
                HStack(spacing:24) {
                    ForEach(Array(group.items.dropFirst(row*columns).prefix(columns))) { card($0) }
                }
            }
        }
        .padding(42).frame(maxWidth:.infinity,minHeight:305)
        .glassEffect(.regular,in:RoundedRectangle(cornerRadius:46))
    }

    private func color(_ tile:Tile) -> Color {
        switch tile {
        case .warm, .lights, .nintendo: .orange
        case .stop, .tvOff: .pink
        case .game, .sleep: .purple
        case .lock, .desktop, .entrance: .mint
        default: .cyan
        }
    }

    private func card(_ tile:Tile) -> some View {
        Button {
            guard !busy else {return}
            recent=tile
            result=""
            if tile == .entrance {entrance=true;return}
            if snapshot?.car.contains(tile)==true,vehicleRequest?.pending==true {
                result="The Tucson is still responding. You can use the other controls."
                return
            }
            if tile == .game { playing=true;return }
            busy=true
            Task { await choose(tile) }
        } label: {
            VStack(spacing:16){
                Image(systemName:tile.symbol).font(.system(size:43,weight:.medium))
                    .foregroundStyle(focus==tile ? Color.black : color(tile))
                Text(tile.name).font(.system(size:29,weight:.medium)).lineLimit(1).minimumScaleFactor(0.72)
            }.frame(maxWidth:.infinity,minHeight:140)
                .foregroundStyle(focus==tile ? Color.black : .white)
                .background(focus==tile ? Color.white.opacity(0.94) : Color.clear)
                .contentShape(Rectangle())
        }.buttonStyle(.card).focused($focus,equals:tile).accessibilityIdentifier(tile.id)
    }

    private func refresh(manual:Bool=false) async {
        guard !loading || manual else {return}
        updateGeneration+=1
        let generation=updateGeneration
        loading=true
        defer { if generation==updateGeneration {loading=false} }
        do {
            let next:DrawerSnapshot
            if fixture {
                next=DrawerSnapshot(title:"Drawers",previous:false,car:[.warm,.cool,.stop,.lock],
                    groups:[.init(title:"Living Room",items:[.steam,.nintendo,.tvOff]),
                            .init(title:"Together",items:[.game,.refresh])],
                    status:.init(climate:"off",engine:"off",lock:"locked",updated:nil),source:"Preview")
            } else {
                guard let client else {throw ConnectionError.setup}
                if manual {next=try await client.updateVehicle()}
                else {next=try await client.snapshot()}
            }
            guard !Task.isCancelled,generation==updateGeneration else {return}
            let first=snapshot==nil
            snapshot=next
            if vehicleRequest?.pending==true && next.vehicleRequest==nil {
                result="The last request could not be verified. Check the vehicle before retrying."
            }
            vehicleRequest=next.vehicleRequest
            if manual {result="Latest available Bluelink reading loaded"}
            online=true
            message=next.source=="Offline" ? "Connected  ·  Vehicle offline" : next.source
            let ids = next.groups.flatMap(\.items).map(\.id).joined(separator:",")
            client?.report("connected · \(next.car.count) vehicle controls · \(ids) · \(next.source)")
            if first {focus = next.car.first ?? next.groups.first?.items.first}
            navigate()
        } catch {
            guard !Task.isCancelled,generation==updateGeneration else {return}
            if manual {
                result=(error as? ConnectionError) == .busy
                    ? "A check ran recently. Showing the last available reading."
                    : "Couldn’t refresh Bluelink. Showing the last available reading."
                return
            }
            message=(error as? ConnectionError)?.localizedDescription ?? "Connection lost"
            client?.report("offline · \((error as NSError).code) · \(message)")
            online=false
        }
    }

    private func choose(_ tile:Tile) async {
        defer {busy=false}
        if tile == .refresh {
            result="Checking home status…"
            await refresh(manual:online && vehicleRequest?.pending != true)
            if result=="Checking home status…" {result=online ? "Home connected" : message}
            return
        }
        if fixture {
            review=Selection(tile:tile,review:Review(confirmation:"test",title:tile.name))
            return
        }
        guard online,let client else {result="Reconnect before using this action.";return}
        do {
            let prepared=try await client.prepare(tile)
            if phase == .active {review=Selection(tile:tile,review:prepared)}
        } catch {result=(error as? ConnectionError)?.localizedDescription ?? "Couldn’t prepare request."}
    }

    private func submit(_ selection:Selection) async {
        defer {busy=false}
        guard let client,!fixture else {return}
        result="Sending request…"
        do {
            if let operation=try await client.send(selection.tile,selection.review) {
                updateGeneration+=1
                loading=false
                vehicleRequest=operation
                result=""
                return
            }
            result=[.steam,.nintendo,.hdmi1,.tvOff].contains(selection.tile)
                ? "Desktop sent the TV command." : "Request accepted. Check the next status update for the result."
            await refresh()
        } catch {result=(error as? ConnectionError)?.localizedDescription ?? "Delivery uncertain. Check the device before retrying."}
    }
}

private struct ReviewCard: View {
    let tile:Tile
    let title:String
    let send:()->Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var cancel:Bool
    var body:some View {
        VStack(spacing:32){
            Image(systemName:tile.symbol).font(.system(size:64,weight:.medium))
            Text(title+"?").font(.title2.bold())
            if tile == .steam || tile == .nintendo {
                Text("This pauses Apple TV and selects HDMI \(tile == .steam ? 2 : 3).")
            } else if tile == .tvOff {
                Text("This pauses Apple TV and turns off the living room TV.")
            } else if tile == .warm || tile == .cool {
                Text("\(tile == .warm ? 74 : 68)°F   ·   5 minutes")
                Text("Climate can start the engine. Only continue if the car is outdoors and safe to start.")
                    .multilineTextAlignment(.center).frame(maxWidth:800)
            }
            HStack(spacing:35){
                Button("Cancel"){dismiss()}.focused($cancel).accessibilityIdentifier("dismissReview")
                Button("Confirm",action:send).accessibilityIdentifier("confirmAction")
            }
        }.padding(65).onAppear{cancel=true}
    }
}
