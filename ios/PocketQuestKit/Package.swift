// swift-tools-version: 6.0
import PackageDescription

// Platform-independent game logic: level generator, art pipeline, story.
// No UIKit/Vision/SpriteKit here, so `swift test` runs on macOS and Linux.
let package = Package(
    name: "PocketQuestKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "PocketQuestKit", targets: ["PocketQuestKit"])],
    targets: [
        .target(name: "PocketQuestKit"),
        .testTarget(
            name: "PocketQuestKitTests",
            dependencies: ["PocketQuestKit"],
            resources: [.copy("Vectors")]
        ),
    ]
)
