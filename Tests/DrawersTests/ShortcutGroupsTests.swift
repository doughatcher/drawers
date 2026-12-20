import XCTest
@testable import Drawers

final class ShortcutGroupsTests: XCTestCase {
    private func item(_ name:String,_ folder:String? = nil) -> AppleShortcut {
        AppleShortcut(id:UUID(),name:name,folder:folder)
    }
    func testRoomNamesAndWholeHouseScenes() {
        for name in ["Lights Off","Sleep Lighting","Turn all lights on","Evening lights","Dim the lights to 40%"] {
            XCTAssertEqual(item(name).automaticGroup,.lights,name)
        }
        for name in ["Turn the Living Room lights on","Lights – LIVING ROOM","Living Room Lamps Off","Dim lights in the living room"] {
            XCTAssertEqual(item(name).automaticGroup,.room("Living Room"),name)
        }
        XCTAssertEqual(item("Office bulb").automaticGroup,.room("Office"))
        XCTAssertEqual(item("Off","Kitchen Lights").automaticGroup,.room("Kitchen"))
        XCTAssertEqual(item("Off","Lighting").automaticGroup,.lights)
        for name in ["Flashlight","Flight status","Highlights","Clean the Office","Card","Reboot"] {
            XCTAssertEqual(item(name).automaticGroup,.ungrouped,name)
        }
    }
    func testFoldersTakePrecedenceOverHeuristics() {
        XCTAssertEqual(item("Refresh","Tucson").automaticGroup,.car)
        XCTAssertEqual(item("Sleep","DESKTOP").automaticGroup,.desktop)
        XCTAssertEqual(item("Car Lights","My car").automaticGroup,.car)
        XCTAssertEqual(item("Find My Car").automaticGroup,.car)
        XCTAssertEqual(item("Desktop Mode").automaticGroup,.desktop)
    }
    @MainActor func testOrganizationAndSelectionSurviveRenameWithoutRunningActions() async {
        let domain = "DrawersTests.\(UUID())"
        let store = UserDefaults(suiteName:domain)!
        defer { store.removePersistentDomain(forName:domain) }
        let lock = item("Lock","Tucson"), scene = item("Lights Off"), lamp = item("Hall Lamp")
        let items = [lock,scene,lamp]
        let model = ShortcutLibrary(store:store) { command in
            XCTAssertEqual(command,.list)
            return items
        }
        await model.refresh()
        XCTAssertEqual(model.selection,.car)
        XCTAssertEqual(model.entries(.lights),[scene,lamp])
        XCTAssertEqual(model.entries(.room("Hall")),[lamp])
        XCTAssertFalse(model.saveGroup("  ",room:true))
        XCTAssertFalse(model.saveGroup("hall",room:true))
        XCTAssertFalse(model.saveGroup("Desktop",room:false))
        XCTAssertTrue(model.saveGroup(" Study  ",room:true))
        model.move(scene,to:.room("Study"))
        model.pin(scene.id)
        model.select(.room("Study"))
        let renamed = AppleShortcut(id:scene.id,name:"Evening Routine")
        let next = ShortcutLibrary(store:store) { command in
            XCTAssertEqual(command,.list)
            return [renamed,lock,lamp]
        }
        await next.refresh()
        XCTAssertEqual(next.selection,.room("Study"))
        XCTAssertEqual(next.entries(next.selection),[renamed])
        XCTAssertTrue(next.saveGroup("Office",room:true,replacing:.room("Study")))
        XCTAssertEqual(next.entries(.room("Office")),[renamed])
        XCTAssertTrue(next.saveGroup("Favorites",room:false))
        next.move(renamed,to:.group("Favorites"))
        XCTAssertEqual(next.entries(.group("Favorites")),[renamed])
        XCTAssertEqual(next.entries(.lights),[lamp])
        XCTAssertEqual(next.entries(.pinned),[renamed])
        next.removeGroup(.group("Favorites"))
        XCTAssertEqual(next.selection,.all)
        XCTAssertEqual(next.entries(.ungrouped),[renamed])
        next.move(lock,to:.ungrouped)
        XCTAssertEqual(next.entries(.car),[])
        next.move(lock,to:nil)
        XCTAssertEqual(next.entries(.car),[lock])
        XCTAssertEqual(next.entries(.all).count,3)
    }
}
