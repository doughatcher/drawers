import SwiftUI
import WatchKit
import UserNotifications

final class ParkedController:WKUserNotificationHostingController<ParkedView> {
    private var delivered=Date.distantPast
    private var expiry:Task<Void,Never>?
    override var body:ParkedView {ParkedView(delivered:delivered)}
    override func didReceive(_ notification:UNNotification) {
        delivered=notification.date
        expiry?.cancel()
        guard ParkingTicket.fresh(delivered) else {notificationActions=[];return}
        // The system action below the illustration handles touch and Double Tap.
        let delay=max(0,120+delivered.timeIntervalSinceNow)
        expiry=Task { [weak self] in
            do {try await Task.sleep(for:.seconds(delay))} catch {return}
            self?.notificationActions=[]
            self?.performDismissAction()
        }
    }
}
struct ParkedView:View {
    let delivered:Date
    var body:some View {
        VStack(spacing:5){
            Image(systemName:"lock.open.fill").font(.largeTitle).foregroundStyle(.cyan)
            Text(ParkingTicket.fresh(delivered) ? "Lock the Tucson?" : "Reminder expired").font(.headline)
            if ParkingTicket.fresh(delivered) {
                Text(delivered.addingTimeInterval(120),style:.timer).font(.caption.monospacedDigit())
            }
        }.frame(maxWidth:.infinity).multilineTextAlignment(.center)
    }
}
