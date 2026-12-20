import SwiftUI

struct MobileEntrance:View {
    @ObservedObject var home:HomeRemote
    @StateObject private var model:EntranceModel
    @Environment(\.scenePhase) private var phase
    @State private var viewing=false
    @State private var frame:UIImage?
    @State private var note=""
    init(home:HomeRemote) {
        self.home=home
        _model=StateObject(wrappedValue:EntranceModel(fixture:home.fixture))
    }
    var body:some View {
        ScrollView {
            VStack(spacing:13){
                if let frame,viewing,phase == .active {
                    Image(uiImage:frame).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius:17))
                }
                if !viewing {
                    Image(systemName:model.state == .locked ? "lock.fill" : model.state == .open ? "lock.open.fill" : "door.left.hand.closed")
                        .font(.largeTitle).foregroundStyle(model.state == .locked ? .mint : .orange)
                    Text(model.state.label).font(.title3.bold())
                    Text(model.detail).foregroundStyle(.secondary).font(.footnote)
                    if model.state == .locked || model.state == .open {
                        Button(model.state == .locked ? "Unlock…" : "Lock…") {model.prepare()}
                            .disabled(model.writing).accessibilityIdentifier("reviewDoor")
                    } else {
                        Button("Check again"){Task {await model.check()}}.disabled(model.writing)
                    }
                }
                Button {frame=nil;viewing.toggle();note=viewing ? "Connecting…" : ""} label:{
                    Label(viewing ? "Stop video" : "Nest Doorbell",systemImage:viewing ? "stop.fill":"video.doorbell.fill")
                        .lineLimit(1).minimumScaleFactor(0.72)
                }.disabled(model.writing).accessibilityIdentifier("nestView")
                if !note.isEmpty { Text(note).font(.footnote).foregroundStyle(.secondary) }
            }.multilineTextAlignment(.center).padding(.vertical,8).frame(maxWidth:.infinity)
        }
        .navigationTitle("Front Door")
        .task(id:phase){
            if phase == .active {await model.observe()}
            else {model.pause();viewing=false;frame=nil}
        }
        .onDisappear {model.pause();viewing=false;frame=nil}
        .task(id:viewing){
            guard viewing,phase == .active else {return}
            do {
                guard let client=home.client,!home.fixture else {throw ConnectionError.setup}
                let end=Date().addingTimeInterval(120)
                while !Task.isCancelled,viewing,phase == .active,Date()<end {
                    let data=try await client.doorbellFrame()
                    guard !Task.isCancelled,viewing,phase == .active else {return}
                    guard let image=UIImage(data:data) else {throw ConnectionError.unavailable}
                    frame=image
                    note=""
                    #if os(watchOS)
                    try await Task.sleep(for:.seconds(1))
                    #else
                    try await Task.sleep(for:.milliseconds(260))
                    #endif
                }
                guard !Task.isCancelled else {return}
                note="Session ended."
            } catch {
                guard !Task.isCancelled else {return}
                note=(error as? ConnectionError) == .setup ? "Connect Nest in Home Assistant and allow this viewer." : "Doorbell unavailable."
            }
            viewing=false
            frame=nil
        }
        .sheet(item:$model.review) {review in
            ScrollView {
                VStack(spacing:12) {
                    Text(review.verb+" the front door?").font(.headline)
                    Text("Entrance · SwitchBot Lock Vision").font(.footnote).foregroundStyle(.secondary)
                    Button("Cancel",role:.cancel){model.review=nil}
                    Button(review.verb+" door") {
                        guard phase == .active,model.review?.id == review.id else {return}
                        model.review=nil
                        Task {await model.confirm(review)}
                    }.buttonStyle(.borderedProminent).accessibilityIdentifier("confirmDoor")
                }.padding().multilineTextAlignment(.center)
            }
            #if os(iOS)
            .presentationDetents([.medium,.large])
            #endif
        }
    }
}
