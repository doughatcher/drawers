import SwiftUI
import AppIntents

struct ShowStartDrawer: AppIntent {
    static let title: LocalizedStringResource = "Show Start Drawer"
    static let description = IntentDescription("Show favorite apps and shortcuts in a compact panel.")

    func perform() async throws -> some IntentResult & ShowsSnippetIntent {
        UserDefaults.standard.set(false, forKey: DrawerSnippet.key)
        return .result(snippetIntent: DrawerSnippet())
    }
}

struct DrawerSnippet: SnippetIntent {
    static let key = "snippetShowsCar"
    static let title: LocalizedStringResource = "Start Drawer"
    static let isDiscoverable = false
    @MainActor
    func perform() async throws -> some IntentResult & ShowsSnippetView {
        let car = UserDefaults.standard.bool(forKey: Self.key)
        return .result(view: VStack {
            if car {
                CarPanel(snippet:true,back:nil)
            } else {
                FavoritesPanel(snippet:true, showCar:nil)
            }
        }.padding(.horizontal,10).padding(.vertical,6))
    }
}

struct SetDrawerPage: AppIntent {
    static let title: LocalizedStringResource = "Change drawer page"
    static let isDiscoverable = false
    @Parameter(title: "Show Tucson") var car: Bool
    init() {}
    init(car:Bool) { self.car = car }
    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(car, forKey:DrawerSnippet.key)
        return .result()
    }
}

struct OpenDrawerItem: AppIntent {
    static let title: LocalizedStringResource = "Open drawer item"
    static let isDiscoverable = false
    static var supportedModes: IntentModes { .foreground(.immediate) }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @Parameter(title:"Item") var item:String
    init() {}
    init(item:String) { self.item = item }
    @MainActor func perform() async throws -> some IntentResult {
        Launcher.shared.select(item)
        return .result()
    }
}

struct DrawerShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent:ShowTucson(),phrases:["Show my Tucson in \(.applicationName)"],
                    shortTitle:"Show Tucson",systemImageName:"car.side.fill")
        AppShortcut(intent:MarkTucsonParked(),phrases:["Remember my parking spot with \(.applicationName)"],
                    shortTitle:"Parked Tucson",systemImageName:"parkingsign.circle")
        AppShortcut(intent:ShowStartDrawer(),
                    phrases:["Show \(.applicationName)", "Open my favorites in \(.applicationName)"],
                    shortTitle:"Show Start Drawer",systemImageName:"rectangle.stack.fill")
    }
}
