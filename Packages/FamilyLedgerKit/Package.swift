// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FamilyLedgerKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "LedgerCore", targets: ["LedgerCore"]),
        .library(name: "LedgerData", targets: ["LedgerData"]),
        .library(name: "LedgerFeatures", targets: ["LedgerFeatures"]),
    ],
    targets: [
        // Domain models, Money, repository protocols, in-memory fakes. Must not import Firebase.
        .target(name: "LedgerCore"),

        // Firebase implementations of LedgerCore protocols. Firebase SDK is added in T4.
        .target(name: "LedgerData", dependencies: ["LedgerCore"]),

        // SwiftUI screens and view models. Depends on LedgerCore only.
        .target(
            name: "LedgerFeatures",
            dependencies: ["LedgerCore"],
            resources: [.process("Resources")]
        ),

        .testTarget(name: "LedgerCoreTests", dependencies: ["LedgerCore"]),
        .testTarget(name: "LedgerFeaturesTests", dependencies: ["LedgerFeatures"]),
    ]
)
