// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "swiftui-preview-snapshots",
    platforms: [
        .iOS(.v13),
        .tvOS(.v13),
        .macOS(.v10_15),
    ],
    products: [
        .library(
            name: "PreviewSnapshots",
            targets: ["PreviewSnapshots"]
        ),
        
        .library(
            name: "PreviewSnapshotsTesting",
            targets: ["PreviewSnapshotsTesting"]
        ),
        .library(
            name: "PreviewSnapshotsCatalog",
            targets: ["PreviewSnapshotsCatalog"]
        ),
        .executable(name: "preview-catalog", targets: ["PreviewCatalogCommand"]),
    ],
    dependencies: [
        .package(url: "https://github.com/pointfreeco/swift-snapshot-testing", from: "1.19.7"),
    ],
    targets: [
        // PreviewSnapshots target with no dependencies that can be imported into app code
        .target(
            name: "PreviewSnapshots",
            dependencies: []
        ),
        
        // PreviewSnapshotsTesting target that depends on SnapshotTesting for use in tests
        .target(
            name: "PreviewSnapshotsTesting",
            dependencies: [
                "PreviewSnapshots",
                "PreviewSnapshotsCatalog",
                .product(name: "SnapshotTesting", package: "swift-snapshot-testing"),
            ]
        ),
        
        .target(
            name: "PreviewSnapshotsCatalog",
            resources: [.process("Resources")]
        ),
        .executableTarget(
            name: "PreviewCatalogCommand",
            dependencies: ["PreviewSnapshotsCatalog"]
        ),
        .testTarget(
            name: "PreviewSnapshotsCatalogTests",
            dependencies: ["PreviewSnapshotsCatalog"]
        ),

        // Tests
        .testTarget(
            name: "PreviewSnapshotsTests",
            dependencies: [
                "PreviewSnapshots",
                "PreviewSnapshotsTesting",
            ],
            exclude: ["__Snapshots__"]
        ),
    ]
)
