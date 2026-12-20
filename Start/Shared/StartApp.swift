import SwiftUI

@main
struct StartDrawerApp: App {
    #if os(iOS) || os(watchOS)
    init() { Parking.shared.install() }
    #endif
    var body: some Scene {
        WindowGroup {
            #if os(watchOS)
            WatchDrawer()
            #elseif os(tvOS)
            TVDrawer()
            #else
            PocketDrawer()
            #endif
        }
        #if os(watchOS)
        WKNotificationScene(controller:ParkedController.self,category:ParkingTicket.category)
        #endif
    }
}
