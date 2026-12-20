import Foundation
@preconcurrency import WatchConnectivity

// A paired iPhone can report a watch's public fingerprint to the developer Mac.
// This never transports a credential, commands or an approval decision.
final class WatchPair:NSObject,WCSessionDelegate,@unchecked Sendable {
    static let shared=WatchPair()
    func start() {
        guard WCSession.isSupported(),WCSession.default.activationState == .notActivated else {return}
        WCSession.default.delegate=self
        WCSession.default.activate()
    }
    private func location(_ name:String)->URL {
        FileManager.default.urls(for:.cachesDirectory,in:.userDomainMask)[0].appendingPathComponent("drawers-"+name+".txt")
    }
    private func record(_ value:String,_ name:String) {
        try? Data(value.utf8).write(to:location(name),options:.atomic)
    }
    func session(_ session:WCSession,activationDidCompleteWith state:WCSessionActivationState,error:Error?) {
        guard state == .activated else {return}
        #if os(iOS)
        sessionWatchStateDidChange(session)
        self.session(session,didReceiveApplicationContext:session.receivedApplicationContext)
        #else
        self.session(session,didReceiveApplicationContext:session.receivedApplicationContext)
        if let id=try? String(contentsOf:location("id"),encoding:.utf8),id.count==64 {
            try? session.updateApplicationContext(["watchID":id])
        }
        #endif
    }
    #if os(iOS)
    func sessionWatchStateDidChange(_ session:WCSession) {
        let status=session.isPaired ? (session.isWatchAppInstalled ? "installed" : "paired") : "missing"
        record(status,"watch-status")
        if status=="installed" {Task { @MainActor in MusicSignal.sync() }}
        if status != "installed" {try? FileManager.default.removeItem(at:location("watch-id"))}
    }
    func session(_ session:WCSession,didReceiveApplicationContext context:[String:Any]) {
        guard session.isPaired,session.isWatchAppInstalled,let hash=context["watchID"] as? String,
              hash.utf8.count==64,hash.allSatisfy({$0.isHexDigit}) else {return}
        record(hash,"watch-id")
    }
    func sessionDidBecomeInactive(_ session:WCSession) {}
    func sessionDidDeactivate(_ session:WCSession) {
        try? FileManager.default.removeItem(at:location("watch-id"))
        start()
    }
    #else
    func session(_ session:WCSession,didReceiveApplicationContext context:[String:Any]) {
        FaceSignal.receive(context["musicUntil"] as? Double ?? 0)
    }
    #endif
}
