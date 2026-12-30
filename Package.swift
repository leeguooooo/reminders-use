// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "reminders-use",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "Core", swiftSettings: [.enableUpcomingFeature("BareSlashRegexLiterals")]),
        .executableTarget(name: "reminders-use", dependencies: ["Core"], linkerSettings: [.linkedFramework("EventKit"), .linkedFramework("AppKit")]),
        .testTarget(name: "CoreTests", dependencies: ["Core"]),
    ]
)
