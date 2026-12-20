import SwiftUI

struct PendingAction:Identifiable {
    let tile:Tile
    let request:Review
    let deadline:Date
    var id:String {request.confirmation}
    var note:String {
        switch tile {
        case .warm,.cool: "\(tile == .warm ? 74 : 68)°F for 5 minutes. The engine may start. Only use outdoors, away from enclosed spaces."
        case .stop: "End the current climate session."
        case .lock: "Lock the Tucson doors."
        case .steam: "Pause Apple TV and select HDMI 2."
        case .nintendo: "Pause Apple TV and select HDMI 3."
        case .hdmi1: "Select HDMI 1."
        case .tvOff: "Pause playback and turn off the living room TV."
        default: ""
        }
    }
}

@MainActor
final class HomeRemote:ObservableObject {
    @Published var review:PendingAction?
    @Published var message=""
    @Published private(set) var summary="Connecting…"
    @Published private(set) var snapshot:DrawerSnapshot?
    @Published private(set) var sending=false
    private var active=false
    private var generation=0
    private var revision=0
    private(set) var client:BridgeClient?
    private var receipt:VehicleRequest?
    var fixture:Bool {
        #if DEBUG && targetEnvironment(simulator)
        CommandLine.arguments.contains("-sampleHome")
        #else
        false
        #endif
    }

    var room:[Tile] {
        snapshot?.groups.flatMap(\.items).filter{[.steam,.nintendo,.hdmi1,.tvOff].contains($0)} ?? []
    }
    var car:[Tile] {snapshot?.car.filter{[.warm,.cool,.stop,.lock].contains($0)} ?? []}
    var ready:Bool {snapshot != nil}
    var caption:String {
        guard let status=snapshot?.status else {return summary}
        let lock=status.lock=="locked" ? "Locked" : status.lock=="unlocked" ? "Unlocked" : "Lock unknown"
        let climate=status.climate=="on" ? "Climate on" : status.climate=="off" ? "Climate off" : "Climate unknown"
        return lock+" · "+climate
    }
    func pause() {
        active=false
        generation+=1
        review=nil
    }

    func connect() async {
        active=true
        generation+=1
        let epoch=generation
        #if DEBUG && targetEnvironment(simulator)
        if CommandLine.arguments.contains("-offline") {summary="Offline";return}
        if fixture {
            snapshot=DrawerSnapshot(title:"Drawers",previous:false,car:[.warm,.cool,.stop,.lock],
                groups:[.init(title:"Living Room",items:[.steam,.nintendo,.tvOff])],
                status:.init(climate:"off",engine:"off",lock:"locked",updated:nil),source:"Preview")
            summary="Preview"
            return
        }
        #endif
        if client==nil {client=try? BridgeClient()}
        #if !os(macOS)
        WatchPair.shared.start()
        #endif
        guard client != nil else {summary="Home setup required";return}
        while !Task.isCancelled && active && generation==epoch {
            if review==nil && !sending {await refresh()}
            do {try await Task.sleep(for:.seconds(receipt?.pending==true ? 2 : ready ? 12 : 6))}
            catch {return}
        }
    }

    func refresh(manual:Bool=false) async {
        guard active,let client,!sending else {return}
        revision+=1
        let key=revision,epoch=generation
        if manual {message="Checking Bluelink…"}
        do {
            let fresh:DrawerSnapshot
            if manual {fresh=try await client.updateVehicle()} else {fresh=try await client.snapshot()}
            guard active,key==revision,epoch==generation,!Task.isCancelled else {return}
            snapshot=fresh
            summary="Connected"
            client.report("connected · \(car.count) vehicle controls · \(room.count) inputs · \(fresh.source)")
            if manual {message="Latest available reading loaded."}
            if let op=fresh.vehicleRequest,op != receipt {message=op.message}
            if receipt?.pending==true && fresh.vehicleRequest==nil {message="No receipt. Check Status before retrying."}
            receipt=fresh.vehicleRequest
        } catch {
            guard active,key==revision,epoch==generation,!Task.isCancelled else {return}
            if manual {message=(error as? ConnectionError) == .busy ? "Please wait 30 seconds between checks." : "Refresh failed. Check the vehicle.";return}
            snapshot=nil
            summary=(error as? ConnectionError) == .unpaired ? "Pair device · "+client.shortID : "Home offline"
            client.report(summary)
        }
    }

    func prepare(_ tile:Tile) async {
        guard active,!sending,review==nil,car.contains(tile) || room.contains(tile) else {return}
        if car.contains(tile),receipt?.pending==true {message=receipt!.message;return}
        let epoch=generation
        let expires=Date().addingTimeInterval(30)
        sending=true
        message=""
        defer {sending=false}
        do {
            let request:Review
            if fixture {request=Review(confirmation:UUID().uuidString,title:tile.name+" · Preview")}
            else if let client {request=try await client.prepare(tile)}
            else {return}
            guard active,generation==epoch,Date()<expires else {return}
            review=PendingAction(tile:tile,request:request,deadline:expires)
        } catch {message="Couldn’t open review. Nothing sent."}
    }

    func confirm(_ action:PendingAction) {
        guard active,!sending,review?.id==action.id else {return}
        review=nil
        guard Date()<action.deadline else {message="Review expired. Nothing sent.";return}
        guard !fixture,let client else {message="Preview only.";return}
        revision+=1
        sending=true
        message="Sending…"
        Task {
            defer {sending=false}
            guard active,Date()<action.deadline else {message="Review closed. Nothing sent.";return}
            do {
                if let request=try await client.send(action.tile,action.request) {
                    receipt=request
                    message=request.message
                } else {message="Desktop sent the TV command."}
            } catch {
                message=(error as? ConnectionError)?.localizedDescription ?? "Check the device before trying again."
            }
        }
    }
}

struct HomeReview:View {
    @ObservedObject var home:HomeRemote
    let action:PendingAction
    @Environment(\.scenePhase) private var phase
    var body:some View {
        ScrollView {
            VStack(spacing:12) {
                Image(systemName:action.tile.symbol).font(.title).foregroundStyle(.cyan)
                Text(action.request.title+"?").font(.headline)
                Text(action.note).font(.footnote).foregroundStyle(.secondary)
                Button("Cancel",role:.cancel) {home.review=nil}
                Button("Confirm") {
                    #if os(macOS)
                    // The drawer is an AppKit panel and has no SwiftUI scene.
                    if NSApp.keyWindow != nil {home.confirm(action)}
                    #else
                    if phase == .active {home.confirm(action)}
                    #endif
                }
                    .buttonStyle(.borderedProminent).accessibilityIdentifier("confirmHome")
            }.multilineTextAlignment(.center).padding()
        }
    }
}

struct RemoteTile:View {
    @ObservedObject var home:HomeRemote
    let tile:Tile
    var body:some View {
        Button { Task {await home.prepare(tile)} } label:{
            HStack(spacing:5) {
                Image(systemName:tile.symbol)
                    .foregroundStyle([.warm,.nintendo].contains(tile) ? .orange : [.stop,.tvOff].contains(tile) ? .pink : tile == .lock ? .mint : .cyan)
                Text(tile.name).lineLimit(1).minimumScaleFactor(0.65)
            }
            .font(.system(size:14,weight:.semibold))
            .frame(maxWidth:.infinity,minHeight:41).background(.white.opacity(0.13),in:Capsule()).contentShape(Capsule())
        }.buttonStyle(.plain).disabled(home.sending).accessibilityIdentifier("direct-"+tile.id)
    }
}
