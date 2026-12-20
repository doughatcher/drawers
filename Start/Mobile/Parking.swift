import AppIntents
import CoreLocation
import UserNotifications
import SwiftUI

#if os(iOS)
struct ShowTucson:AppIntent {
    static let title:LocalizedStringResource="Show Tucson Controls"
    static let description=IntentDescription("Open the Tucson card without sending a command.")
    static var supportedModes:IntentModes {.foreground(.immediate)}
    @MainActor func perform() async throws -> some IntentResult {
        Launcher.shared.openCar()
        return .result()
    }
}
#endif

struct MarkTucsonParked:AppIntent {
    static let title:LocalizedStringResource="Remind Me When I Leave the Tucson"
    static let description=IntentDescription("Use your current parking spot for a one-time reminder to check the doors.")
    static var supportedModes:IntentModes {.foreground(.immediate)}
    static var authenticationPolicy:IntentAuthenticationPolicy {.requiresLocalDeviceAuthentication}
    @MainActor func perform() async throws -> some IntentResult {
        #if os(iOS)
        Launcher.shared.openCar()
        #else
        WatchNavigation.shared.page = .car
        #endif
        Parking.shared.arm(fromDisconnect:true)
        return .result()
    }
}

// A single local exit notification. No trip log, location upload or background polling.
@MainActor final class Parking:NSObject,ObservableObject,@preconcurrency CLLocationManagerDelegate,
      @preconcurrency UNUserNotificationCenterDelegate {
    static let shared=Parking()
    private static let identifier="drawers.parked"
    private let alerts=UNUserNotificationCenter.current()
    private var manager:CLLocationManager?
    private var serial=0
    @Published private(set) var note=""
    @Published private(set) var busy=false
    @Published private(set) var armed=false

    func install() {
        alerts.delegate=self
        let action=UNNotificationAction(identifier:ParkingTicket.lock,title:"Lock Tucson",
            options:[.authenticationRequired],icon:.init(systemImageName:"lock.open.fill"))
        alerts.setNotificationCategories([UNNotificationCategory(identifier:ParkingTicket.category,
            actions:[action],intentIdentifiers:[],options:[])])
    }
    func inspect() async {
        for item in await alerts.deliveredNotifications() where item.request.identifier==Self.identifier && !ParkingTicket.fresh(item.date) {
            alerts.removeDeliveredNotifications(withIdentifiers:[Self.identifier])
        }
        let pending=await alerts.pendingNotificationRequests()
        guard !busy else {return}
        armed=pending.contains{$0.identifier==Self.identifier}
        if armed {note="Reminder set for this parking spot."}
        else if note=="Reminder set for this parking spot." {note=""}
    }
    func cancel(){
        serial+=1
        UserDefaults.standard.removeObject(forKey:"parkedAt")
        UserDefaults.standard.removeObject(forKey:"parkingTicket")
        manager?.delegate=nil
        manager=nil
        alerts.removePendingNotificationRequests(withIdentifiers:[Self.identifier])
        alerts.removeDeliveredNotifications(withIdentifiers:[Self.identifier])
        busy=false;armed=false;note="Reminder canceled."
    }
    private func fail(_ text:String) {
        manager?.delegate=nil;manager=nil
        note=text;busy=false
    }
    func arm(fromDisconnect:Bool=false) {
        guard !busy else {return}
        if fromDisconnect && ParkingTicket.duplicate(UserDefaults.standard.object(forKey:"parkedAt") as? Date) {
            note="Already marked this stop."
            return
        }
        busy=true
        note="Checking permissions…"
        serial+=1
        let generation=serial
        Task {
            let ok=(try? await alerts.requestAuthorization(options:[.alert,.sound]))==true
            guard generation==serial else {return}
            guard ok else {fail("Allow notifications in Settings to get reminders.");return}
            #if os(iOS)
            guard CLLocationManager.isMonitoringAvailable(for:CLCircularRegion.self) else {
                fail("Location reminders aren’t available on this device.");return
            }
            #endif
            let location=CLLocationManager()
            manager=location
            location.desiredAccuracy=kCLLocationAccuracyBest
            location.delegate=self
            if location.authorizationStatus == .notDetermined {location.requestWhenInUseAuthorization()}
            else {locationManagerDidChangeAuthorization(location)}
        }
    }
    func locationManagerDidChangeAuthorization(_ location:CLLocationManager) {
        guard manager===location,busy else {return}
        switch location.authorizationStatus {
        case .notDetermined: return
        case .authorizedWhenInUse,.authorizedAlways:
            guard location.accuracyAuthorization == .fullAccuracy else {
                fail("Enable Precise Location for the parking reminder.");return
            }
            note="Locating this parking spot…"
            location.requestLocation()
        default: fail("Allow location while using Drawers in Settings.")
        }
    }
    func locationManager(_ location:CLLocationManager,didFailWithError error:Error) {
        if manager===location {fail("No reliable parking location. Try again outside.")}
    }
    func locationManager(_ location:CLLocationManager,didUpdateLocations samples:[CLLocation]){
        guard manager===location,busy else {return}
        location.delegate=nil;manager=nil
        guard let fix=samples.last,fix.horizontalAccuracy>=0,fix.horizontalAccuracy<=65,
              abs(fix.timestamp.timeIntervalSinceNow)<30 else {fail("No precise parking fix. Try again outside.");return}
        let region=CLCircularRegion(center:fix.coordinate,radius:125,identifier:Self.identifier)
        region.notifyOnEntry=false;region.notifyOnExit=true
        let content=UNMutableNotificationContent()
        let ticket=UUID().uuidString
        content.categoryIdentifier=ParkingTicket.category
        content.userInfo=["ticket":ticket]
        content.title="Lock the Tucson?"
        content.body="You left the parking area. Lock is available for two minutes."
        content.sound = .default
        let request=UNNotificationRequest(identifier:Self.identifier,content:content,
            trigger:UNLocationNotificationTrigger(region:region,repeats:false))
        let generation=serial
        Task {
            do {
                try await alerts.add(request)
                guard generation==serial else {return}
                alerts.removeDeliveredNotifications(withIdentifiers:[Self.identifier])
                UserDefaults.standard.set(ticket,forKey:"parkingTicket")
                UserDefaults.standard.set(Date(),forKey:"parkedAt")
                armed=true;busy=false;note="Reminder set for this parking spot."
            } catch {fail("Couldn’t schedule a parking reminder.")}
        }
    }
    func userNotificationCenter(_ center:UNUserNotificationCenter,willPresent notification:UNNotification) async -> UNNotificationPresentationOptions {
        [.banner,.sound]
    }
    func userNotificationCenter(_ center:UNUserNotificationCenter,didReceive response:UNNotificationResponse) async {
        let item=response.notification
        guard item.request.identifier==Self.identifier,
              item.request.content.categoryIdentifier==ParkingTicket.category else {return}
        armed=false
        if response.actionIdentifier==UNNotificationDefaultActionIdentifier {
            #if os(iOS)
            Launcher.shared.openCar()
            #else
            WatchNavigation.shared.page = .car
            #endif
            return
        }
        guard response.actionIdentifier==ParkingTicket.lock,
              let ticket=item.request.content.userInfo["ticket"] as? String,
              ticket==UserDefaults.standard.string(forKey:"parkingTicket") else {return}
        // Consume before any suspension. Only the explicit lock action can send.
        UserDefaults.standard.removeObject(forKey:"parkingTicket")
        alerts.removeDeliveredNotifications(withIdentifiers:[Self.identifier])
        var feedback="Time expired. No lock request sent."
        if ParkingTicket.fresh(item.date) {
            var submitted=false
            do {
                let service=try BridgeClient()
                let review=try await service.prepare(.lock)
                if ParkingTicket.fresh(item.date) {
                    submitted=true
                    _=try await service.send(.lock,review)
                    feedback="Lock requested. Check the Tucson status for confirmation."
                }
            } catch {
                feedback=submitted ? "Delivery unconfirmed. Check the Tucson." : "No request sent. Check your home connection."
            }
        }
        note=feedback
        let receipt=UNMutableNotificationContent()
        receipt.title="Tucson"
        receipt.body=feedback
        try? await alerts.add(UNNotificationRequest(identifier:"drawers.parked.receipt",content:receipt,trigger:nil))
    }
}
