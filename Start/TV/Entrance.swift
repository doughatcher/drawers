import SwiftUI

struct EntranceView:View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @StateObject private var model:EntranceModel
    let client:BridgeClient?
    let fixture:Bool
    @State private var viewing=false
    init(client:BridgeClient?,fixture:Bool){
        self.client=client
        self.fixture=fixture
        _model=StateObject(wrappedValue:EntranceModel(fixture:fixture))
    }
    var body:some View {
        ZStack {
            Dusk()
            Color.black.opacity(0.34).ignoresSafeArea()
            VStack(alignment:.leading,spacing:38) {
                HStack{
                    Button("Back"){dismiss()}.accessibilityIdentifier("doorBack").frame(width:570)
                    Text("Front Door").font(.system(size:58,weight:.semibold)).padding(.leading,18)
                    Spacer()
                }
                HStack(spacing:38) {
                    VStack(spacing:28){
                        Image(systemName:model.state == .locked ? "lock.fill" : model.state == .open ? "lock.open.fill" : "door.left.hand.closed")
                            .font(.system(size:96,weight:.medium)).foregroundStyle(model.state == .locked ? Color.mint : .orange)
                        Text(model.state.label).font(.system(size:60,weight:.semibold))
                        Text(model.detail).font(.system(size:28)).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center).frame(height:85)
                        if model.state == .locked || model.state == .open {
                            Button(model.state == .locked ? "Unlock…" : "Lock…"){model.prepare()}
                                .disabled(model.writing).accessibilityIdentifier("doorReview")
                        } else {
                            Button("Check again"){Task {await model.check()}}.disabled(model.writing)
                        }
                    }.padding(42).frame(width:570,height:595)
                        .glassEffect(.regular,in:RoundedRectangle(cornerRadius:50)).focusSection()
                    DoorbellView(client:client,fixture:fixture,viewing:$viewing)
                        .frame(width:1020,height:595).glassEffect(.regular,in:RoundedRectangle(cornerRadius:50)).focusSection()
                }
            }.foregroundStyle(.white).frame(width:1628)
        }
        .preferredColorScheme(.dark)
        .task(id:phase){
            if phase == .active {await model.observe()}
            else {model.pause();viewing=false}
        }
        .onDisappear {model.pause();viewing=false}
        .sheet(item:$model.review) {review in
            DoorConfirmation(request:review){
                model.review=nil
                guard phase == .active else {return}
                Task {await model.confirm(review)}
            }
        }
    }
}

private struct DoorConfirmation: View {
    let request:DoorReview
    let send:()->Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var cancel:Bool
    var body:some View {
        VStack(spacing:36){
            Image(systemName:request.lock ? "lock.fill":"lock.open.fill").font(.system(size:68))
            Text(request.verb+" the front door?").font(.title2.bold())
            Text("Entrance  ·  SwitchBot Lock Vision").foregroundStyle(.secondary)
            HStack(spacing:48) {
                Button("Cancel"){dismiss()}.focused($cancel).accessibilityIdentifier("doorCancel")
                Button(request.verb+" door",action:send).accessibilityIdentifier("confirmDoor")
            }
        }.padding(70).onAppear{cancel=true}
    }
}
