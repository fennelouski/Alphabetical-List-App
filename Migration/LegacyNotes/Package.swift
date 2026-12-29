// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "LegacyNotes",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [.library(name: "LegacyNotes", targets: ["LegacyNotes"])],
    targets: [
        .target(name: "LegacyNotes"),
        .testTarget(name: "LegacyNotesTests", dependencies: ["LegacyNotes"])
    ]
)
