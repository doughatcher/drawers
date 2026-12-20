import Foundation
import Security
import WidgetKit
import EventKit

// A separate keychain group for small complication hints. It cannot read the home credential.
enum FaceSignal {
    private static func query(_ name:String)->[String:Any]? {
        guard let group=Bundle.main.object(forInfoDictionaryKey:"FaceGroup") as? String,
              group.hasSuffix(".drawers.watchsignal") else {return nil}
        return [kSecClass as String:kSecClassGenericPassword,kSecAttrService as String:"DrawersFace",
                kSecAttrAccessGroup as String:group,kSecAttrAccount as String:name]
    }
    static func read(_ name:String)->Double {
        guard var q=query(name) else {return 0}
        q[kSecReturnData as String]=true
        var value:CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary,&value)==errSecSuccess,let data=value as? Data else {return 0}
        return Double(String(decoding:data,as:UTF8.self)) ?? 0
    }
    @discardableResult static func save(_ value:Double,_ name:String)->Bool {
        guard var q=query(name) else {return false}
        let update=[kSecValueData as String:Data(String(value).utf8)]
        var status=SecItemUpdate(q as CFDictionary,update as CFDictionary)
        if status==errSecItemNotFound {
            q[kSecAttrAccessible as String]=kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            status=SecItemAdd(q.merging(update){_,new in new} as CFDictionary,nil)
        }
        if status==errSecSuccess {WidgetCenter.shared.reloadTimelines(ofKind:"DrawersLauncher")}
        return status==errSecSuccess
    }
    static func receive(_ value:Double) {
        let now=Date().timeIntervalSince1970
        let new=value>now && value<=now+180 ? value : 0
        if new != read("music") {save(new,"music")}
    }
    static func events(after now:Date)->[Date] {
        guard read("calendar")==1,EKEventStore.authorizationStatus(for:.event) == .fullAccess else {return []}
        let store=EKEventStore()
        let predicate=store.predicateForEvents(withStart:now,end:now.addingTimeInterval(86400),calendars:nil)
        return Array(Set(store.events(matching:predicate).filter {
            !$0.isAllDay && $0.status != .canceled && $0.startDate>now
        }.map { $0.startDate! })).sorted().prefix(8).map{$0}
    }
}
