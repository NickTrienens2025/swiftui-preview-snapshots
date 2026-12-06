# Render production SwiftUI components

## Choose the targets

| App structure | Where the fixtures go | What runs |
|---|---|---|
| Components in one app module | The app's iOS unit-test bundle can construct the real views through `@testable import MyApp`. | One app-hosted test exports one gallery. |
| Components in three importable modules | One test bundle depends on the modules, for example `DesignSystem`, `CheckoutUI`, and `ProfileUI`. The app module can also be one of the three. | One test imports all three and captures them sequentially into a single gallery. |
| Three independent app executables or incompatible target environments | Put a capture test in each applicable iOS host. For shared components, use an importable UI library when the project already has one. | Export a separate result and gallery per host. The generator has no cross-process merge operation. |

## Wire the package

1. In Xcode, add the catalog-enabled **local package directory** under Package Dependencies. For SwiftPM use `.package(path: "../swiftui-preview-snapshots")`, adjusting the relative path. For CI, make that checkout available at the same path or pin a committed revision of the fork that contains the catalog products. Check its manifest for `preview-catalog` and its sources for `SnapshotCatalogGenerator`.
2. For fixtures defined in the test bundle, add the **PreviewSnapshots** and **PreviewSnapshotsTesting** products to that bundle. Production targets need no new dependency for this layout. If a component module defines shared canvas fixtures containing `PreviewSnapshots<T>`, link **PreviewSnapshots** to that module. **PreviewSnapshotsTesting** brings in SnapshotTesting and belongs in the capture test. Its catalog types are re-exported.
3. Add the owning libraries/products as test dependencies. For an app target, select the app as the unit test's Host Application. Use the real Swift module names in imports. Debug testability gives `@testable import` access to internal views. A private view needs a fixture in its own source file or a test through its enclosing component. Scope optional canvas fixtures with `#if DEBUG` if they should be omitted from release.
4. Include the test bundle in the scheme's Test action or active test plan. Choose an installed iOS simulator. Configure the host's usual test launch arguments before running if startup normally authenticates, opens a production database, or starts network services.

For a remote SwiftPM dependency, once the catalog commit is available on the fork, use this revision:

```swift
.package(
    url: "https://github.com/NickTrienens2025/swiftui-preview-snapshots.git",
    revision: "c8529a00ad8d10b39106d48c4c96fb85f8c9c1ce"
)
```

A consumer Swift package with all three UI targets in that package can declare this test target. For a UI library from another package use its `.product(name:package:)` dependency.

```swift
.testTarget(
    name: "CatalogTests",
    dependencies: [
        "DesignSystem", "CheckoutUI", "ProfileUI",
        .product(name: "PreviewSnapshots", package: "swiftui-preview-snapshots"),
        .product(name: "PreviewSnapshotsTesting", package: "swiftui-preview-snapshots"),
    ]
)
```

## Write the capture test

Put the following in the iOS unit-test bundle. Replace the module names and view initializers with your own. For a single app module, use `@testable import MyApp` and keep the captures for its components. An existing named preview collection can be passed directly to `capture`. Register each component explicitly, including any that also have a `#Preview`.

```swift
import Foundation
import XCTest
import PreviewSnapshots
import PreviewSnapshotsTesting
@testable import DesignSystem
@testable import CheckoutUI
@testable import ProfileUI

final class CatalogTests: XCTestCase {
    @MainActor
    func test_exportCatalog() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let generator = try SnapshotCatalogGenerator(directory: directory)
        let variants = SnapshotVariant.matrix(textSizes: [.large])
        let states: [PreviewSnapshots<String>.Configuration] = [
            .init(name: "Sample", state: "Ready")
        ]

        try await generator.capture(
            PreviewSnapshots(configurations: states) { Badge(title: $0) },
            component: "DesignSystem.Badge", variants: variants
        )
        try await generator.capture(
            PreviewSnapshots(configurations: states) { OrderSummary(title: $0) },
            component: "CheckoutUI.OrderSummary", variants: variants
        )
        try await generator.capture(
            PreviewSnapshots(configurations: states) { Avatar(title: $0) },
            component: "ProfileUI.Avatar", variants: variants
        )

        XCTAssertEqual(generator.catalog.entries.count, 3 * states.count * variants.count)
        try SnapshotCatalogHTMLGenerator.generate(in: directory)
        let gallery = XCTAttachment(compressedContentsOfDirectory: directory)
        gallery.name = "ComponentCatalog.zip"
        gallery.lifetime = .keepAlways
        add(gallery)
    }
}
```

Adjust the expected count to match the registered fixtures. This example produces six PNGs, one state per component in light and dark. Omit the `variants` argument for the full 24 variants per state (72 images here). A generator starts a new manifest on initialization. Use a unique working directory per export and stable, distinct component and state names.

Build fixtures from value seeds. Inside the configuration closure, supply the environment objects, fonts, module-bundled assets, locale, and loaded/mock data the real view needs. A newly constructed view gets fresh local SwiftUI state per variant. A model instance stored directly in the configuration can carry mutations into later variants. Use a fixture factory when the model is mutable. Choose an explicit canvas size for components designed for sheets, widgets, or smaller containers. This renderer captures SwiftUI content in an iOS host. System chrome and live extension behavior need their own tests.

## Run and retrieve the gallery

Run from the consumer checkout. Replace the workspace, scheme, test bundle and simulator with the names from your project. For an xcodeproj use `-project MyApp.xcodeproj`; for a Swift package run in the package directory with its scheme.

```sh
run_dir=$(mktemp -d)
xcodebuild test -workspace MyApp.xcworkspace -scheme MyApp \
  -configuration Debug -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.2' \
  -only-testing:MyAppTests/CatalogTests/test_exportCatalog \
  -parallel-testing-enabled NO -resultBundlePath "$run_dir/Catalog.xcresult"
```

Open the result in Xcode and save the **ComponentCatalog.zip** attachment from the passing test, then expand it and open `index.html`. For command-line extraction, use the skill's helper:

```sh
python3 "$skill_dir/scripts/export_gallery.py" "$run_dir/Catalog.xcresult" "$run_dir/gallery"
open "$run_dir/gallery/index.html"
```

Set `skill_dir` to the directory containing this skill's `SKILL.md`. Archive the complete gallery folder in CI. Its HTML references the PNGs under `images/`. Pin the simulator model and runtime for pixel-baseline assertions. Catalog export itself takes fresh captures and writes no assertion baselines.
