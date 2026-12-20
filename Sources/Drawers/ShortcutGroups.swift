import Foundation

// Only explicit local edits are stored. Folder membership, action names
// and inferred rooms are rebuilt from Shortcuts on refresh.
enum ShortcutGroup: Hashable, Codable, Identifiable {
    case all, pinned, car, desktop, lights, ungrouped
    case room(String), group(String)

    var id: Self { self }
    var title: String {
        switch self {
        case .all: "All Shortcuts"
        case .pinned: "Pinned"
        case .car: "Car"
        case .desktop: "Desktop"
        case .lights: "All lights"
        case .ungrouped: "Ungrouped"
        case .room(let name), .group(let name): name
        }
    }
    var isRoom: Bool { if case .room = self { return true }; return false }
    var isLighting: Bool { self == .lights || isRoom }

    private static let lightWords: Set<String> = ["light","lights","lighting","lamp","lamps","bulb","bulbs"]
    private static let modifiers: Set<String> = [
        "turn","switch","all","my","the","in","on","off","out","toggle","set","to","for","a","at",
        "enable","disable","dim","brighten","bright","brightness","warm","cool","white","red","blue",
        "green","night","morning","day","evening","bedtime","sleep","time","scene","mode","ambient",
        "home","house","everywhere","and","down","up","lower","raise","start","stop","by","percent"
    ]
    private static func words(_ name:String) -> [String] {
        name.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
    static func folder(_ name:String) -> Self? {
        let tokens = words(name)
        switch tokens.joined(separator:" ") {
        case "tucson", "my car", "car", "hyundai tucson": return .car
        case "my desktop", "desktop": return .desktop
        default: return lightGroup(tokens)
        }
    }
    private static func lightGroup(_ words:[String]) -> Self? {
        guard !lightWords.isDisjoint(with:words) else { return nil }
        let room = words.filter { !lightWords.contains($0) && !modifiers.contains($0) && Int($0) == nil }
        guard !room.isEmpty && room.count <= 4 else { return .lights }
        return .room(room.joined(separator:" ").capitalized)
    }
    static func automatic(name:String,folder:String? = nil) -> Self {
        let tokens = words(name)
        if let folder, let group = self.folder(folder) {
            if group == .lights { return lightGroup(tokens) ?? .lights }
            return group
        }
        if tokens.contains("tucson") || tokens.contains("car") { return .car }
        if tokens.contains("desktop") { return .desktop }
        return lightGroup(tokens) ?? .ungrouped
    }
}

struct ShortcutGroups: Codable {
    private(set) var created: [ShortcutGroup] = []
    private(set) var assignments: [UUID:ShortcutGroup] = [:]
    var selected: ShortcutGroup?
    func group(for item:AppleShortcut) -> ShortcutGroup {
        assignments[item.id] ?? item.automaticGroup
    }

    // Also offer discovered rooms as destinations. A manual assignment
    // keeps its room available if the original light is later renamed.
    func destinations(_ items:[AppleShortcut]) -> [ShortcutGroup] {
        let custom = created.filter { !$0.isRoom }
        let discovered = items.map { group(for:$0) }.filter(\.isRoom)
        let rooms = Set(created.filter(\.isRoom) + discovered).sorted {
            $0.title.localizedStandardCompare($1.title) == .orderedAscending
        }
        return [.car,.desktop] + custom + [.lights] + rooms
    }

    func named(_ name:String, room:Bool, items:[AppleShortcut], replacing:ShortcutGroup? = nil) -> ShortcutGroup? {
        let title = name.trimmingCharacters(in:.whitespacesAndNewlines)
        let taken = destinations(items) + [.all,.pinned,.ungrouped]
        guard !title.isEmpty, title.count <= 40, !title.contains(where:\.isNewline),
              !taken.contains(where: { $0 != replacing && $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame })
              else { return nil }
        return room ? .room(title) : .group(title)
    }

    mutating func move(_ id:UUID,to group:ShortcutGroup?) {
        assignments[id] = group
    }
    mutating func create(_ group:ShortcutGroup) {
        created.append(group)
        selected = group
    }
    mutating func replace(_ group:ShortcutGroup,with replacement:ShortcutGroup?) {
        guard let index = created.firstIndex(of:group) else { return }
        if let replacement { created[index] = replacement }
        else { created.remove(at:index) }
        for (id,value) in assignments where value == group { assignments[id] = replacement }
        if selected == group { selected = replacement ?? .all }
    }
}
