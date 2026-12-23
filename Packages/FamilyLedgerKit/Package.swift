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
    dependencies: [
        // Pinned exactly: the generated Xcode project (and its Package.resolved) is not committed.
        .package(url: "https://github.com/firebase/firebase-ios-sdk.git", exact: "13.3.0"),
    ],
    targets: [
        // Domain models, Money, repository protocols, in-memory fakes. Must not import Firebase.
        .target(name: "LedgerCore", resources: [.process("Resources")]),

        // Firebase implementations of LedgerCore protocols.
        .target(
            name: "LedgerData",
            dependencies: [
                "LedgerCore",
                .product(name: "FirebaseAuth", package: "firebase-ios-sdk"),
                .product(name: "FirebaseFirestore", package: "firebase-ios-sdk"),
            ]
        ),

        // SwiftUI screens and view models. Depends on LedgerCore only.
        .target(
            name: "LedgerFeatures",
            dependencies: ["LedgerCore"],
            resources: [.process("Resources")]
        ),

        // `Vectors` holds JSON shared with the Android app: see docs/DATA-CONTRACT.md.
        .testTarget(name: "LedgerCoreTests", dependencies: ["LedgerCore"], resources: [.copy("Vectors")]),
        // Mapping only: these tests never configure Firebase or use the network.
        .testTarget(
            name: "LedgerDataTests",
            dependencies: [
                "LedgerData",
                .product(name: "FirebaseFirestore", package: "firebase-ios-sdk"),
            ]
        ),
        .testTarget(name: "LedgerFeaturesTests", dependencies: ["LedgerFeatures"]),
    ]
)
