// swift-tools-version: 6.2
import PackageDescription

// Domain contracts and policy. No SwiftUI, PhotoKit, EventKit or networking here:
// platform code lives in the app target and talks to these types.
let package = Package(
    name: "AIThingCore",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [.library(name: "AIThingCore", targets: ["AIThingCore"])],
    targets: [
        .target(name: "AIThingCore", resources: [.process("Resources")]),
        .testTarget(name: "AIThingCoreTests", dependencies: ["AIThingCore"]),
    ]
)
