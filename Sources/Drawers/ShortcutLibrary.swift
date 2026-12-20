import Foundation
import Combine

struct AppleShortcut: Identifiable, Equatable, Sendable {
    let id: UUID
    let name: String

    // Parse the final identifier, preserving spaces, emoji and parentheses in names.
    static func parse(_ text:String) -> [Self] {
        var seen = Set<UUID>()
        return text.split(whereSeparator: { $0.isNewline }).compactMap { line -> Self? in
            guard line.last == ")", let open = line.lastIndex(of:"("), open > line.startIndex,
                  line[line.index(before:open)] == " ",
                  let id = UUID(uuidString:String(line[line.index(after:open)..<line.index(before:line.endIndex)])) else { return nil }
            let name = String(line[..<open]).trimmingCharacters(in:.whitespaces)
            guard !name.isEmpty, seen.insert(id).inserted else { return nil }
            return Self(id:id,name:name)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }
}

// Never interpolate names into a shell command or forward input from the drawer.
// Only the listing goes through a pipe. Shortcut results stay out of Drawers.
enum ShortcutCommand: Equatable, Sendable {
    case list
    case run(UUID)
    var arguments: [String] {
        switch self {
        case .list: return ["list","--show-identifiers"]
        case .run(let id): return ["run",id.uuidString]
        }
    }
    enum Failure: Error { case failed, unreadable }
    func execute() throws -> [AppleShortcut] {
        let task = Process()
        task.executableURL = URL(fileURLWithPath:"/usr/bin/shortcuts")
        task.arguments = arguments
        task.standardInput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        let pipe = self == .list ? Pipe() : nil
        if let pipe { task.standardOutput = pipe }
        else { task.standardOutput = FileHandle.nullDevice }
        try task.run()
        let data = pipe?.fileHandleForReading.readDataToEndOfFile()
        task.waitUntilExit()
        guard task.terminationReason == .exit, task.terminationStatus == 0 else { throw Failure.failed }
        guard let data else { return [] }
        let text = String(decoding:data,as:UTF8.self)
        let result = AppleShortcut.parse(text)
        if result.isEmpty && !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty { throw Failure.unreadable }
        return result
    }
}

@MainActor final class ShortcutLibrary: ObservableObject {
    typealias Execute = @Sendable (ShortcutCommand) throws -> [AppleShortcut]
    private let execute: Execute
    private let store: UserDefaults
    private let key = "pinnedShortcutIDs"
    @Published private(set) var items: [AppleShortcut] = []
    @Published private(set) var pins: [UUID]
    @Published private(set) var loading = false
    @Published private(set) var running: Set<UUID> = []
    @Published private(set) var completed: Set<UUID> = []
    @Published private(set) var failed: Set<UUID> = []
    @Published var status: String?
    @Published var query = ""

    init(store:UserDefaults = .standard, execute:@escaping Execute = { try $0.execute() }) {
        self.store = store
        self.execute = execute
        var seen = Set<UUID>()
        pins = (store.stringArray(forKey:key) ?? []).compactMap(UUID.init(uuidString:)).filter { seen.insert($0).inserted }
    }
    var matches: [AppleShortcut] {
        let phrase = query.trimmingCharacters(in:.whitespacesAndNewlines)
        return phrase.isEmpty ? items : items.filter { $0.name.localizedStandardContains(phrase) }
    }
    var pinned: [AppleShortcut] {
        let found = matches
        return pins.compactMap { id in found.first { $0.id == id } }
    }
    var others: [AppleShortcut] { matches.filter { !pins.contains($0.id) } }
    func pin(_ id:UUID) {
        guard items.contains(where: { $0.id == id }) else { return }
        if let index = pins.firstIndex(of:id) { pins.remove(at:index) }
        else { pins.append(id) }
        store.set(pins.map(\.uuidString),forKey:key)
    }
    func refresh() async {
        guard !loading else { return }
        loading = true
        status = nil
        defer { loading = false }
        do {
            items = try await Task.detached(priority:.userInitiated) { [execute] in try execute(.list) }.value
        } catch {
            status = "Couldn’t read your shortcuts. Open Shortcuts to check access, then refresh."
        }
    }
    func run(_ item:AppleShortcut) async {
        guard items.contains(item), !running.contains(item.id), !completed.contains(item.id) else { return }
        let id = item.id
        running.insert(id)
        failed.remove(id)
        status = nil
        do {
            _ = try await Task.detached(priority:.userInitiated) { [execute] in try execute(.run(id)) }.value
            running.remove(id)
            completed.insert(id)
            try? await Task.sleep(for:.seconds(1.5))
            completed.remove(id)
        } catch {
            running.remove(id)
            failed.insert(id)
            status = "“\(item.name)” didn’t finish. Check the shortcut and any permission prompts."
        }
    }
}
