import SwiftUI
import CoreImage
import CoreImage.CIFilterBuiltins

struct GameView: View {
    let client: BridgeClient?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var board: Board?
    @State private var code: CGImage?
    @State private var busy = false
    @State private var problem = ""
    @FocusState private var focus: Int?

    var body:some View {
        ZStack {
            Dusk()
            Color.black.opacity(0.4).ignoresSafeArea()
            HStack(spacing:85) {
                VStack(alignment:.leading,spacing:26) {
                    Text("Tic-tac-toe").font(.system(size:66,weight:.semibold))
                    Text(problem.isEmpty ? turn : problem).font(.system(size:35,weight:.medium)).accessibilityIdentifier("turn")
                    if let code {
                        Image(decorative:code,scale:1).interpolation(.none).resizable()
                            .frame(width:202,height:202).padding(28).background(.white,in:RoundedRectangle(cornerRadius:25))
                    }
                    Text("Play both sides with the remote or scan on the same Wi-Fi to play O.").frame(maxWidth:545,alignment:.leading)
                        .font(.system(size:28)).foregroundStyle(.white.opacity(0.85))
                    HStack(spacing:30){
                        Button("Back"){dismiss()}.accessibilityIdentifier("gameBack")
                        Button("New game"){move(-1)}.accessibilityIdentifier("reset")
                    }
                }.padding(45).frame(width:705,alignment:.leading)
                    .glassEffect(.regular,in:RoundedRectangle(cornerRadius:52))
                VStack(spacing:24) {
                    ForEach(0..<3,id:\.self){row in
                        HStack(spacing:24) {
                            ForEach(0..<3,id:\.self){col in
                                let i=row*3+col
                                let mark=board?.cells[i] ?? ""
                                Button{move(i)}label:{
                                    Text(mark).font(.system(size:108,weight:.semibold,design:.rounded))
                                        .foregroundStyle(focus==i ? Color.black : mark=="X" ? .cyan : .orange)
                                        .frame(width:207,height:207)
                                        .background(focus==i ? Color.white : Color.black.opacity(0.32))
                                }.buttonStyle(.card).focused($focus,equals:i)
                                    .accessibilityIdentifier("cell\(i)").accessibilityLabel("Square \(i+1), \(mark.isEmpty ? "empty":mark)")
                            }
                        }
                    }
                }
            }
        }.foregroundStyle(.white).preferredColorScheme(.dark)
        .task(id:phase) {
            guard phase == .active else {return}
            while !Task.isCancelled {
                if !busy {await update(nil)}
                do {try await Task.sleep(for:.milliseconds(900))}catch{return}
            }
        }
        .onExitCommand {dismiss()}
    }
    private var turn:String {
        guard let board else {return "Joining…"}
        if board.result=="draw"{return "A draw!"}
        if !board.result.isEmpty{return "\(board.result) wins!"}
        return "\(board.next)’s turn"
    }
    private func move(_ i:Int){
        guard !busy,let board, i<0 || (board.cells[i].isEmpty && board.result.isEmpty) else {return}
        Task {await update(i)}
    }
    private func update(_ i:Int?) async {
        guard let client,!busy else {return}
        busy=true
        defer {busy=false}
        do {
            let next=try await client.board(position:i,revision:board?.revision ?? "")
            if board?.join != next.join, let link=next.join {
                let qr=CIFilter.qrCodeGenerator()
                qr.message=Data(link.utf8)
                qr.correctionLevel="M"
                if let img=qr.outputImage {code=CIContext().createCGImage(img,from:img.extent)}
            }
            if board==nil || i == -1 {focus=4}
            if next.revision != board?.revision {board=next}
            problem=""
        } catch {
            problem="Reconnecting…"
        }
    }
}
