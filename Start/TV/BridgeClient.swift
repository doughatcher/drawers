import Foundation
import CryptoKit
import Security

enum Tile: String, Codable, Identifiable, Sendable {
    case warm, cool, stop, lock, game, refresh, desktop, displays, lights, sleep, hdmi1, tvOff
    case steam, nintendo, entrance
    var id: String { rawValue }
    var name: String {
        switch self {
        case .warm: "Warm"
        case .cool: "Cool"
        case .stop: "Stop"
        case .lock: "Lock"
        case .game: "Tic-tac-toe"
        case .refresh: "Status"
        case .desktop: "Desktop"
        case .displays: "Displays"
        case .lights: "Lights off"
        case .sleep: "Sleep"
        case .hdmi1: "Apple TV"
        case .steam: "Steam"
        case .nintendo: "Switch"
        case .entrance: "Front Door"
        case .tvOff: "TV off"
        }
    }
    var symbol: String {
        switch self {
        case .warm: "sun.max.fill"
        case .cool: "snowflake"
        case .stop: "stop.fill"
        case .lock: "lock.fill"
        case .game: "square.grid.3x3.fill"
        case .steam: "display"
        case .nintendo: "gamecontroller.fill"
        case .entrance: "door.left.hand.closed"
        case .refresh: "arrow.clockwise"
        case .desktop: "desktopcomputer"
        case .displays: "display.2"
        case .lights: "lightbulb.fill"
        case .sleep: "moon.stars.fill"
        case .hdmi1: "cable.connector"
        case .tvOff: "power"
        }
    }
}

struct DrawerSnapshot: Decodable, Sendable {
    struct Group: Decodable, Sendable { let title: String; let items: [Tile] }
    struct Car: Decodable, Sendable {
        let climate, engine, lock: String
        let updated: String?
        var date: Date? {
            let format = ISO8601DateFormatter()
            format.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            return updated.flatMap(format.date)
        }
    }
    let title: String
    let previous: Bool
    let car: [Tile]
    let groups: [Group]
    let status: Car?
    let source: String
    var vehicleRequest: VehicleRequest? = nil
}

struct VehicleRequest: Decodable, Sendable, Equatable {
    let id: Tile
    let reference: String
    let phase: String
    var pending: Bool { phase == "pending" }
    var message: String {
        let state = id == .lock ? "doors locked" : id == .stop ? "climate off" : "climate on"
        switch phase {
        case "pending": return "\(id.name) requested. Waiting for Bluelink…"
        case "notSent": return "Bluelink didn’t connect. No command was sent."
        case "busy": return "Bluelink is busy. No new command was sent."
        case "observed": return "New reading from the Tucson   ·   \(state.capitalized)"
        case "already": return "Already reported \(state). No change verified."
        case "interrupted": return "Lost contact with Bluelink. Check Status before trying again."
        default: return "Bluelink hasn’t confirmed a change. Check Status before trying again."
        }
    }
}

struct Board: Decodable, Sendable {
    let cells: [String]
    let next, result, revision: String
    let join: String?
}

struct Review: Decodable, Sendable {
    let confirmation: String
    let title: String
}

enum ConnectionError: Error, LocalizedError {
    case unpaired, setup, expired, busy, uncertain, unavailable
    var errorDescription: String? {
        switch self {
        case .setup: "Add the home service to this build."
        case .unpaired: "Pair this device with Drawers at home."
        case .expired: "This request expired. Choose the action again."
        case .busy: "Please wait before sending another request."
        case .uncertain: "Delivery uncertain. Check the device before retrying."
        case .unavailable: "Home service unavailable."
        }
    }
}

// Only the digest is exported through the paired developer connection. The token stays in Keychain.
private enum Identity {
    #if os(tvOS)
    static let service = "ltd.hatcher.drawers.tv"
    #else
    static let service = Bundle.main.bundleIdentifier! + ".home"
    #endif
    static func load() throws -> String {
        let attributes: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: Self.service,
            kSecAttrAccount as String: "local-device",
            kSecAttrSynchronizable as String: false
        ]
        var query = attributes
        query[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess, let data = result as? Data, let token = String(data: data, encoding: .utf8) {
            return token
        }
        guard status == errSecItemNotFound else { throw ConnectionError.setup }
        let token = UUID().uuidString + UUID().uuidString
        var item = attributes
        item[kSecValueData as String] = Data(token.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        guard SecItemAdd(item as CFDictionary, nil) == errSecSuccess else { throw ConnectionError.setup }
        return token
    }
}

@MainActor
final class BridgeClient {
    private let token: String
    private let base: URL
    private let session: URLSession
    let shortID: String
    private static func cache(_ name: String, _ value: String) {
        guard var dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else { return }
        #if os(macOS)
        dir=dir.appendingPathComponent("ltd.hatcher.Drawers",isDirectory:true)
        #endif
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try? Data(value.utf8).write(to: dir.appendingPathComponent(name), options: .atomic)
    }
    private var lastReport = ""
    func report(_ text: String) {
        guard text != lastReport else { return }
        lastReport = text
        Self.cache("drawers-state.txt",text)
    }
    init() throws {
        #if os(macOS)
        struct LocalSetup:Decodable {let host:String}
        guard let baseDir=FileManager.default.urls(for:.applicationSupportDirectory,in:.userDomainMask).first else {throw ConnectionError.setup}
        let folder=baseDir.appendingPathComponent("Drawers/Publisher")
        let config=try JSONDecoder().decode(LocalSetup.self,from:Data(contentsOf:folder.appendingPathComponent("config.json")))
        let host=config.host
        let anchor=try Data(contentsOf:folder.appendingPathComponent("server.der"))
        guard !anchor.isEmpty, !host.isEmpty,let url=URL(string:"https://\(host):8443/v1/"),url.host==host else {throw ConnectionError.setup}
        #endif
        let key = try Identity.load()
        let digest = SHA256.hash(data: Data(key.utf8)).map { String(format:"%02x",$0) }.joined()
        Self.cache("drawers-id.txt",digest)
        shortID = String(digest.prefix(8))
        #if !os(macOS)
        guard let host = Bundle.main.object(forInfoDictionaryKey:"DrawersHost") as? String, !host.isEmpty,
              let pin = Bundle.main.object(forInfoDictionaryKey:"DrawersAnchor") as? String,
              let anchor = Data(base64Encoded:pin), !anchor.isEmpty,
              let url = URL(string:"https://\(host):8443/v1/"), url.host == host else {
            Self.cache("drawers-state.txt","setup")
            throw ConnectionError.setup
        }
        #endif
        base = url
        token = key
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 6
        c.requestCachePolicy = .reloadIgnoringLocalCacheData
        c.httpShouldSetCookies = false
        session = URLSession(configuration:c,delegate:HomeTrust(host:host,certificate:anchor),delegateQueue:nil)
    }
    private func request<T: Decodable>(_ path:String, _ body:[String:Any]?=nil) async throws -> T {
        var req = URLRequest(url:base.appendingPathComponent(path))
        req.setValue("Bearer "+token,forHTTPHeaderField:"Authorization")
        if let body {
            req.httpMethod = "POST"
            req.setValue("application/json",forHTTPHeaderField:"Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject:body)
            req.timeoutInterval = 26
        }
        let (data,response) = try await session.data(for:req)
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200,202: return try JSONDecoder().decode(T.self,from:data)
        case 403 where path == "action": throw ConnectionError.unavailable
        case 401,403: throw ConnectionError.unpaired
        case 409: throw ConnectionError.expired
        case 429: throw ConnectionError.busy
        case 502: throw ConnectionError.uncertain
        default: throw ConnectionError.unavailable
        }
    }
    func snapshot() async throws -> DrawerSnapshot { try await request("drawer") }
    func updateVehicle() async throws -> DrawerSnapshot { try await request("refresh",[:]) }
    func doorbellFrame() async throws -> Data {
        var r=URLRequest(url:base.appendingPathComponent("doorbell"))
        r.setValue("Bearer "+token,forHTTPHeaderField:"Authorization")
        r.timeoutInterval=16
        let (data,response)=try await session.data(for:r)
        guard let http=response as? HTTPURLResponse else {throw ConnectionError.unavailable}
        if [403,404,503].contains(http.statusCode) {throw ConnectionError.setup}
        guard http.statusCode==200,http.mimeType=="image/jpeg",data.count<=900_000 else {throw ConnectionError.unavailable}
        return data
    }
    func prepare(_ tile:Tile) async throws -> Review { try await request("action",["id":tile.id]) }
    func send(_ tile:Tile,_ review:Review) async throws -> VehicleRequest? {
        struct Receipt: Decodable { let accepted:Bool; let vehicleRequest:VehicleRequest? }
        let r: Receipt = try await request("action",["id":tile.id,"confirmation":review.confirmation,"track":true])
        if let operation=r.vehicleRequest,operation.id==tile {return operation}
        guard r.accepted else { throw ConnectionError.uncertain }
        return nil
    }
    func board(position:Int?=nil,revision:String="") async throws -> Board {
        let body:[String:Any]? = position.map { ["position":$0,"revision":revision] }
        let b:Board = try await request("game",body)
        guard b.cells.count==9 else {throw ConnectionError.unavailable}
        return b
    }
}
