import SwiftUI
import MediaPlayer
import WatchConnectivity

@MainActor enum MusicSignal {
    static let preference="shareRecentPlayback"
    static func sync() {
        guard WCSession.isSupported() else {return}
        let session=WCSession.default
        guard session.activationState == .activated, session.isPaired, session.isWatchAppInstalled else {return}
        let sharing=UserDefaults.standard.bool(forKey:preference)
        let playing=sharing && MPMediaLibrary.authorizationStatus() == .authorized
            && MPMusicPlayerController.systemMusicPlayer.playbackState == .playing
        let prior=session.applicationContext["musicUntil"] as? Double ?? 0
        let now=Date().timeIntervalSince1970
        if playing ? prior>now+130 : prior==0 {return}
        try? session.updateApplicationContext(["musicUntil":playing ? now+180 : 0])
    }
}

struct MusicPreference:View {
    @AppStorage(MusicSignal.preference) private var sharing=false
    @State private var denied=false
    var body:some View {
        Section("Watch face") {
            Toggle("Show recent Music playback",isOn:$sharing)
                .onChange(of:sharing){_,on in
                    if on {
                        MPMediaLibrary.requestAuthorization {status in
                            Task { @MainActor in
                                denied=status != .authorized
                                if denied {sharing=false}
                                MusicSignal.sync()
                            }
                        }
                    } else {MusicSignal.sync()}
                }
            Text(denied ? "Allow Media & Apple Music in Settings to use this option." :
                "While Drawers is open, it can send the Watch a three-minute playback hint. No track details are shared.").font(.footnote).foregroundStyle(.secondary)
        }
    }
}
