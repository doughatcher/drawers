// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Drawers",
    platforms: [.macOS("27.0")],
    dependencies: [
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", exact: "1.99.6", traits: [])
    ],
    targets: [
        .executableTarget(name: "Drawers", dependencies: ["SwiftTerm"]),
        .testTarget(name: "DrawersTests", dependencies: ["Drawers"])
    ],
    swiftLanguageModes: [.v5]
)
