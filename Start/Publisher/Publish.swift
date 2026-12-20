import CryptoKit
import Foundation
import Security

private enum Issue: String, Error {
    case credential = "Cannot access the local publisher Keychain item."
    case invalid = "Layout rejected. The last working revision stays live."
    case missing = "Layout missing. Use --restore for the latest saved copy."
    case connection = "Check the home connection and publisher approval."
    case history = "There is no earlier layout to restore."
    case local = "Cannot read the local configuration or write the layout."
}

private func digest(_ data: Data) -> String {
    SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
}

private func identity(create:Bool) throws -> Data {
    let attrs:[String:Any] = [
        kSecClass as String:kSecClassGenericPassword,
        kSecAttrService as String:"ltd.hatcher.drawers.publisher",
        kSecAttrAccount as String:"layout",
        kSecAttrSynchronizable as String:false
    ]
    var read=attrs
    read[kSecReturnData as String]=true
    var result:CFTypeRef?
    let status=SecItemCopyMatching(read as CFDictionary,&result)
    if status==errSecSuccess, let secret=result as? Data {return secret}
    guard create, status==errSecItemNotFound else {throw Issue.credential}
    let secret=Data((UUID().uuidString+UUID().uuidString).utf8)
    var item=attrs
    item[kSecValueData as String]=secret
    item[kSecAttrAccessible as String]=kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    guard SecItemAdd(item as CFDictionary,nil)==errSecSuccess else {throw Issue.credential}
    return secret
}

private typealias Object = [String:Any]

// Do not forward arbitrary file contents, request destinations or shell commands.
private func checked(_ data:Data) throws -> Data {
    guard data.count<=1024, let root=try? JSONSerialization.jsonObject(with:data) as? Object,
          Set(root.keys)==["version","title","groups","car"],
          let version=root["version"] as? NSNumber,CFGetTypeID(version) != CFBooleanGetTypeID(),version==1,
          let title=root["title"] as? String, let groups=root["groups"] as? [Object], groups.count<=8,
          let car=root["car"] as? [String],Set(car).count==car.count,
          Set(car).isSubset(of:["warm","cool","lock","stop"]) else {throw Issue.invalid}
    func valid(_ name:String)->Bool {
        !name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty && name.utf16.count<=22 &&
            name.range(of:#"\p{C}"#,options:.regularExpression)==nil
    }
    guard valid(title) else {throw Issue.invalid}
    var seen=Set<String>()
    let allowed=["desktop","displays","steam","nintendo","hdmi1","tvOff","lights","sleep","game","refresh"]
    for group in groups {
        guard Set(group.keys)==["title","items"], let label=group["title"] as? String,valid(label),
              let items=group["items"] as? [String],(1...6).contains(items.count) else {throw Issue.invalid}
        for item in items {
            guard allowed.contains(item),seen.insert(item).inserted else {throw Issue.invalid}
        }
    }
    guard seen.contains("refresh") else {throw Issue.invalid}
    return try JSONSerialization.data(withJSONObject:root,options:[.sortedKeys])
}

@main
struct Publish {
    static func main() async {
        do {try await run()}
        catch {
            let message=(error as? Issue ?? .local).rawValue
            FileHandle.standardError.write(Data((message+"\n").utf8))
            exit(1)
        }
    }

    static func run() async throws {
        let args=CommandLine.arguments
        let mode=args.count==2 ? args[1] : "--sync"
        if mode=="--enroll" {print(digest(try identity(create:true)));return}
        guard ["--sync","--publish","--restore","--undo","--check"].contains(mode), args.count<=2 else {throw Issue.local}
        let fm=FileManager.default
        let local=URL(fileURLWithPath:args[0]).resolvingSymlinksInPath().deletingLastPathComponent()
        let config=try Data(contentsOf:local.appendingPathComponent("config.json"))
        guard let conf=try JSONSerialization.jsonObject(with:config) as? [String:String],
              let file=conf["file"],let host=conf["host"],let url=URL(string:"https://\(host):8443/v1/menu"),
              host==url.host else {throw Issue.local}
        let layout=URL(fileURLWithPath:file)
        let stamp=local.appendingPathComponent("published.sha256")
        let restoring=mode=="--restore" || mode=="--undo"
        var candidate=Data()
        if !restoring {
            guard fm.fileExists(atPath:file) else {throw Issue.missing}
            let v=try layout.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
            guard v.isRegularFile==true,v.isSymbolicLink != true,(v.fileSize ?? 1025)<=1024 else {throw Issue.invalid}
            candidate=try checked(Data(contentsOf:layout))
            if mode=="--check" {print("Valid layout");return}
            if mode=="--sync", (try? Data(contentsOf:stamp))==Data(digest(candidate).utf8) {return}
        }
        let token=String(decoding:try identity(create:false),as:UTF8.self)
        let pin=try Data(contentsOf:local.appendingPathComponent("server.der"))
        let c=URLSessionConfiguration.ephemeral
        c.httpShouldSetCookies=false
        c.timeoutIntervalForRequest=6
        c.timeoutIntervalForResource=10
        let session=URLSession(configuration:c,delegate:HomeTrust(host:host,certificate:pin),delegateQueue:nil)
        defer {session.invalidateAndCancel()}
        func request(_ body: Data?=nil) async throws -> Data {
            var r=URLRequest(url:url)
            r.setValue("Bearer "+token,forHTTPHeaderField:"Authorization")
            if let body {
                r.httpMethod="POST"
                r.httpBody=body
                r.setValue("application/json",forHTTPHeaderField:"Content-Type")
            }
            guard let (d,response)=try? await session.data(for:r),
                  let status=(response as? HTTPURLResponse)?.statusCode else {throw Issue.connection}
            if status==422 {throw Issue.invalid}
            guard status==200 else {throw Issue.connection}
            return d
        }
        if restoring {
            let history=try await request()
            let n=mode=="--undo" ? 1 : 0
            guard let reply=try JSONSerialization.jsonObject(with:history) as? Object,
                  let states=reply["history"] as? [Object], states.indices.contains(n) else {throw Issue.history}
            candidate=try checked(JSONSerialization.data(withJSONObject:states[n]))
            let pretty=try JSONSerialization.data(withJSONObject:states[n],options:[.prettyPrinted,.sortedKeys])
            try (pretty.count<1024 ? pretty + Data([10]) : candidate).write(to:layout,options:.atomic)
        }
        _=try await request(candidate)
        try Data(digest(candidate).utf8).write(to:stamp,options:.atomic)
        print("Published layout")
    }
}
