import SwiftUI

// Only these identifiers cross devices. Never accept a URL or a shortcut name from a sender.
enum Control: String, Identifiable, CaseIterable, Sendable {
    case warm, cool, lock, find, lights, sleep, desktop, displays
    var id: String { rawValue }
    static let car: [Control] = [.warm, .cool, .lock, .find]
    static let lighting: [Control] = [.lights, .sleep]
    static let desk: [Control] = [.desktop, .displays]
    static let activity = "ltd.hatcher.drawers.review"
    static let scheme = "drawers-start"
    var title: String {
        switch self {
        case .warm: "Warm"
        case .cool: "Cool"
        case .lock: "Lock"
        case .find: "Find"
        case .lights: "Lights off"
        case .sleep: "Sleep"
        case .desktop: "Desktop"
        case .displays: "Displays"
        }
    }
    var shortcut: String {
        switch self {
        case .warm: "Warm Up My Car"
        case .cool: "Cool down My Car"
        case .lock: "Lock My Car"
        case .find: "Find My Car"
        case .lights: "Lights Off"
        case .sleep: "Sleep Lighting"
        case .desktop: "Desktop Mode"
        case .displays: "Toggle Displays"
        }
    }
    var symbol: String {
        switch self {
        case .warm: "sun.max.fill"
        case .cool: "snowflake"
        case .lock: "lock.fill"
        case .find: "location.fill"
        case .lights: "lightbulb.fill"
        case .sleep: "moon.stars.fill"
        case .desktop: "desktopcomputer"
        case .displays: "display.2"
        }
    }
    var tint: Color {
        switch self {
        case .warm: .orange
        case .cool: .cyan
        case .lock: .blue
        case .find: .mint
        case .lights: .yellow
        case .sleep: .indigo
        case .desktop: .teal
        case .displays: .purple
        }
    }
    var reviewURL: URL { URL(string: "\(Self.scheme)://review/\(rawValue)")! }

    static func reviewing(_ url: URL) -> Control? {
        guard url.scheme == scheme, url.host == "review", url.pathComponents.count == 2,
              url.query == nil, url.fragment == nil, url.user == nil, url.port == nil else { return nil }
        return Control(rawValue: url.lastPathComponent)
    }

    #if os(iOS)
    var shortcutURL: URL {
        var parts = URLComponents()
        parts.scheme = "shortcuts"
        parts.host = "run-shortcut"
        parts.queryItems = [URLQueryItem(name: "name", value: shortcut)]
        return parts.url!
    }
    #endif
}

struct Tucson: View {
    var body: some View {
        Image("Tucson").resizable().scaledToFit()
            .shadow(color: .black.opacity(0.24), radius: 4, y: 4)
            .accessibilityLabel("2025 Hyundai Tucson in Hampton Grey")
    }
}

#if !os(watchOS)
struct Dusk: View {
    var body: some View {
        GeometryReader { proxy in
            Image("Dusk").resizable().scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height).clipped()
        }.ignoresSafeArea().accessibilityHidden(true)
    }
}
#endif
