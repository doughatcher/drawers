import AppKit
import XCTest
@testable import Drawers

final class ShortcutLibraryTests: XCTestCase {
    private func storage() -> UserDefaults {
        let domain = "DrawersTests.\(UUID())"
        let store = UserDefaults(suiteName:domain)!
        addTeardownBlock { store.removePersistentDomain(forName:domain) }
        return store
    }
    func testOptionalTabRestoresSelectionAndTogglesOff() {
        let store = storage()
        let tabs = Tabs(store:store)
        XCTAssertFalse(tabs.showsShortcuts)
        XCTAssertEqual(tabs.enabled,[.primary,.terminal])
        tabs.select(1)
        XCTAssertEqual(tabs.next,0)
        tabs.setShortcuts(true)
        XCTAssertEqual(tabs.next,2)
        tabs.select(tabs.next)
        XCTAssertEqual(tabs.active,.shortcuts)
        XCTAssertNil(tabs.active.url)
        XCTAssertEqual(tabs.next,0)
        let again = Tabs(store:store)
        XCTAssertEqual(again.active,.shortcuts)
        again.setShortcuts(false)
        XCTAssertEqual(Tabs(store:store).active,.codex)
        XCTAssertEqual(again.enabled,[.primary,.terminal])
    }
    func testOptionalTabNeverReplacesPrimary() {
        let store = storage()
        let tabs = Tabs(store:store)
        tabs.change(.claude)
        tabs.change(.shortcuts)
        XCTAssertEqual(tabs.active,.claude)
        store.set(2,forKey:"selectedTab")
        XCTAssertEqual(Tabs(store:store).active,.claude)
        tabs.setShortcuts(true)
        tabs.select(1)
        tabs.setShortcuts(false)
        XCTAssertEqual(tabs.active,.terminal)
    }
    func testParseUnicodeParenthesesAndDuplicateNames() {
        let a = UUID(), b = UUID()
        let text = """
        Café (evening) 🌙 (\(a))
        Café (evening) 🌙 (\(b))
        stale copy (\(a))
        incomplete (not an id)
         (\(UUID()))
        """
        let found = AppleShortcut.parse(text)
        XCTAssertEqual(found.count,2)
        XCTAssertEqual(Set(found.map(\.id)),[a,b])
        XCTAssertEqual(found.map(\.name),["Café (evening) 🌙","Café (evening) 🌙"])
    }
    func testUUIDIsOnlyRunArgument() {
        let id = UUID()
        XCTAssertEqual(ShortcutCommand.run(id).arguments,["run",id.uuidString])
        XCTAssertEqual(ShortcutCommand.list.arguments,["list","--show-identifiers"])
    }
    @MainActor func testPinOrderSearchAndRename() async {
        let db = storage()
        let a = AppleShortcut(id:UUID(),name:"Café lights")
        let b = AppleShortcut(id:UUID(),name:"Kitchen")
        let model = ShortcutLibrary(store:db) { command in
            XCTAssertEqual(command,.list)
            return [a,b]
        }
        await model.refresh()
        model.pin(b.id)
        model.pin(a.id)
        XCTAssertEqual(model.pinned,[b,a])
        XCTAssertTrue(model.others.isEmpty)
        model.query = "  CAFE "
        XCTAssertEqual(model.pinned,[a])
        model.pin(a.id)
        XCTAssertEqual(model.others,[a])
        let rename = AppleShortcut(id:b.id,name:"Hall")
        let reloaded = ShortcutLibrary(store:db) { _ in [rename] }
        await reloaded.refresh()
        XCTAssertEqual(reloaded.pinned,[rename])
        XCTAssertFalse(db.dictionaryRepresentation().keys.contains("shortcutNames"))
    }
    @MainActor func testRunOnlyExplicitMatchingShortcutAndIgnoreDoubleClick() async {
        let item = AppleShortcut(id:UUID(),name:"Test")
        let expectation = expectation(description:"one invocation")
        expectation.assertForOverFulfill = true
        let model = ShortcutLibrary(store:storage()) { command in
            if command == .list { return [item] }
            XCTAssertEqual(command,.run(item.id))
            expectation.fulfill()
            return []
        }
        await model.refresh()
        await model.run(AppleShortcut(id:item.id,name:"Old name"))
        async let first:Void = model.run(item)
        async let second:Void = model.run(item)
        _ = await (first,second)
        await fulfillment(of:[expectation],timeout:1)
        XCTAssertTrue(model.running.isEmpty)
        XCTAssertNil(model.status)
    }
    @MainActor func testFailureShownAndNoSensitiveOutputSaved() async {
        let item = AppleShortcut(id:UUID(),name:"Test")
        let model = ShortcutLibrary(store:storage()) { command in
            if command == .list { return [item] }
            throw ShortcutCommand.Failure.failed
        }
        await model.refresh()
        await model.run(item)
        XCTAssertNotNil(model.status)
        XCTAssertTrue(model.failed.contains(item.id))
        XCTAssertFalse(model.running.contains(item.id))
    }
    @MainActor func testLoadingErrorIsDistinctFromEmptyLibrary() async {
        let model = ShortcutLibrary(store:storage()) { _ in throw ShortcutCommand.Failure.failed }
        await model.refresh()
        XCTAssertFalse(model.loading)
        XCTAssertNotNil(model.status)
        let empty = ShortcutLibrary(store:storage()) { _ in [] }
        await empty.refresh()
        XCTAssertNil(empty.status)
        XCTAssertTrue(empty.items.isEmpty)
    }
}
