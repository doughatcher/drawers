import SwiftUI

struct DoorbellView: View {
    let client: BridgeClient?
    let fixture: Bool
    @Binding var viewing:Bool
    @Environment(\.scenePhase) private var phase
    @State private var frame:UIImage?
    @State private var message="Video starts only when you choose Watch."
    @State private var attempt=0
    var body:some View {
        ZStack {
            if let frame,viewing,phase == .active {
                Image(uiImage:frame).resizable().scaledToFit()
                    .frame(width:1020,height:595).clipShape(RoundedRectangle(cornerRadius:50))
                VStack {
                    HStack { Label("Nest Doorbell",systemImage:"video.fill").font(.headline)
                            .padding(20).background(.black.opacity(0.55),in:Capsule());Spacer() }
                    Spacer()
                }.padding(30)
            }
            VStack(spacing:28) {
                if !viewing || frame==nil {
                    Image(systemName:"video.doorbell.fill").font(.system(size:94)).foregroundStyle(.cyan)
                    Text("Nest Doorbell").font(.system(size:50,weight:.semibold))
                    Text(message).font(.system(size:28)).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center).frame(maxWidth:830).frame(height:85)
                } else {Spacer()}
                Button(viewing ? "Stop video" : "Watch"){
                    attempt+=1
                    frame=nil
                    viewing.toggle()
                    message=viewing ? "Connecting to the front door…" : "Video stopped."
                }.accessibilityIdentifier("doorbell")
            }.padding(40)
        }
        .task(id:viewing) {
            guard viewing,phase == .active else {frame=nil;return}
            let current=attempt
            do {
                guard !fixture, let client else {throw ConnectionError.setup}
                let end=Date().addingTimeInterval(120)
                while viewing && phase == .active && !Task.isCancelled && Date()<end {
                    let data=try await client.doorbellFrame()
                    guard !Task.isCancelled,viewing,current==attempt else {return}
                    guard let image=UIImage(data:data) else {throw ConnectionError.unavailable}
                    frame=image
                    try await Task.sleep(for:.milliseconds(150))
                }
                guard !Task.isCancelled,current==attempt else {return}
                message="Session ended."
            } catch {
                guard !Task.isCancelled,current==attempt else {return}
                message=(error as? ConnectionError) == .setup
                    ? "Connect Google Nest in Home Assistant to enable video."
                    : "The camera didn’t respond. Check Home Assistant."
            }
            viewing=false
            frame=nil
        }
    }
}
