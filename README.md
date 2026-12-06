# PreviewSnapshots

Library for sharing view configurations between SwiftUI previews and [SnapshotTesting](https://github.com/pointfreeco/swift-snapshot-testing) snapshot tests.

For an existing iOS app, follow the [production setup for one or three component targets](skills/swiftui-component-catalog/references/production-setup.md). It covers package products, internal views, the XCTest host, and exporting a gallery from the test result. To use the [Codex skill](skills/swiftui-component-catalog/SKILL.md) in a consumer repository, copy the entire `skills/swiftui-component-catalog` directory into that repository’s `.agents/skills/`.

Example request: `$swiftui-component-catalog Set up an offline gallery for DesignSystem, CheckoutUI, and ProfileUI using our app’s unit-test target.`

## Batch component image capture (iOS)

`SnapshotCatalogGenerator` is the capture foundation for a Storybook-style
component catalog. It exports every named state in a `PreviewSnapshots`
collection as PNGs plus a `catalog.json` index. The default matrix is **24 images
per state**: light and dark appearance × all 12 Dynamic Type sizes, including the
five accessibility sizes. This is an image export, so it doesn't require or
update snapshot-test reference images.

For a production app, call the generator on the main actor from an iOS
unit-test bundle. The test can render the app's components while keeping
SnapshotTesting and the catalog exporter out of the shipping app.

```swift
import PreviewSnapshotsTesting
import SwiftUI

@MainActor
func captureComponents(to directory: URL) async throws {
    let generator = try SnapshotCatalogGenerator(directory: directory)
    try await generator.capture(
        ContentView_Previews.snapshots,
        component: "ContentView",
        size: CGSize(width: 390, height: 844),
        scale: 2
    )
    // Add more components to the same catalog with subsequent awaited captures.
    print(generator.manifestURL)
}
```

For a quicker iteration, pass a smaller matrix:

```swift
let variants = SnapshotVariant.matrix(textSizes: [.large, .accessibilityExtraExtraExtraLarge])
try await generator.capture(snapshots, component: "Button", variants: variants)
// 4 images per state: 2 appearances × 2 text sizes.
```

The manifest records the component, state, appearance, text size, relative image
path, canvas size in points, scale, and actual pixel dimensions. It also records
the iOS version and device model. Image paths are generated independently of
component/state labels, so labels can contain spaces or slashes. Successful
captures append to the in-memory catalog and atomically update the manifest.
Create a new generator for each export; it doesn't load an earlier catalog.
New exports use separate image directories; archive or remove old exports when
you no longer need them.

Supply deterministic loaded/error/empty states with mocked data. Views are
recreated for each variant, but reference-type state is still supplied by your
configuration. The canvas has a fixed width and height; choose enough height for
accessibility text and inspect for clipping. The HTML generator turns this index
into a browsable gallery.

### Capture the bundled examples

Select an installed iPhone simulator and run:

```sh
xcrun simctl list devices available
bash scripts/capture-catalog.sh SIMULATOR_UDID
# Optional output directory:
bash scripts/capture-catalog.sh SIMULATOR_UDID /tmp/MyComponentCatalog
```

The script runs only the example catalog export test, then copies its output
from the simulator to `ComponentCatalog/` (ignored by Git). The three example
components have seven states in total, producing **168 PNGs**, `catalog.json`,
and a browsable `index.html` gallery. The capture script invokes the Swift HTML
generator automatically after copying the images.
Add your component collections to `test_exportComponentCatalog` to expand it.

### Generate an HTML gallery from an existing capture

The generator is written in Swift and bundled with the package. Run it without
starting a simulator:

```sh
swift run preview-catalog ComponentCatalog
swift run preview-catalog /tmp/MyComponentCatalog --title "My App Components"
open ComponentCatalog/index.html
```

The gallery provides component search/navigation, state and text-size filters,
light/dark comparisons, a zoomable image inspector, and PNG downloads. Filters
are reflected in the URL fragment, so a copied URL can open a specific view.
It starts at the standard Large text size; select All text sizes to browse the
complete matrix. It handles sparse matrices and empty catalogs.

`index.html` embeds the manifest and all styles/scripts; it opens directly from
disk and requires no server, JavaScript packages, fonts, or external services.
Keep `index.html`, `catalog.json`, and the `images/` directory together when
sharing or serving the catalog. Regenerate the HTML after changing the manifest.
The generator validates manifest version, image paths, dimensions, and duplicate
captures before replacing an existing gallery.

For programmatic use on macOS or iOS, add the `PreviewSnapshotsCatalog` product:

```swift
import PreviewSnapshotsCatalog

let htmlURL = try SnapshotCatalogHTMLGenerator.generate(
    in: directory,
    title: "My App Components"
)
```

This module uses Foundation and doesn't depend on SwiftUI or SnapshotTesting.
`PreviewSnapshotsTesting` re-exports the catalog API for existing capture callers.

## Usage

### In Previews

Import `PreviewSnapshots` and define a static computed `snapshots` property on the `PreviewProvider` implementation.

Provide as many configurations as you'd like within `snapshots` and then return `snapshots.previews` from the `previews` computed property.

```swift
import PreviewSnapshots
import SwiftUI

struct ContentView: View {
    var message: String
    var isEnabled: Bool

    var body: some View { ... }
}

// MARK: - Previews

struct ContentView_Previews: PreviewProvider {
    static var previews: some View {
        snapshots.previews.previewLayout(.sizeThatFits)
    }

    static var snapshots: PreviewSnapshots<String> {
        PreviewSnapshots(
            configurations: [
                .init(name: "Short Message", state: "Test"),

                .init(name: "Medium Message", state: "Medium length message"),

                .init(name: "Long Message", state: "This is a much longer message than the other messages being tested"),
            ],
            configure: { state in
                ContentView(message: state, isEnabled: true).padding()
            }
        )
    }
}
```

Xcode will create an individual SwiftUI Preview for each configuration that's provided.

Pass read-only configuration values into the view as ordinary properties. When
a configuration supplies the starting value for an editable control, declare
its storage as private `@State` without a default and assign the starting value
in the view's initializer. The counter in `test_tupleState` uses this pattern.
SwiftUI preserves the edited count while the view keeps the same identity.

<img alt="screen shot of adding package to Xcode" src=".readme_assets/xcode_previews.png">

### In Snapshot Tests

Import `PreviewSnapshotsTesting` and call `ContentView_Previews.snapshots.assertSnapshots()` within a test.

`PreviewSnapshotsTesting` will generate a separate snapshot for each configuration defined within `snapshots` and compare the to the reference on disk.

See the [SnapshotTesting](https://github.com/pointfreeco/swift-snapshot-testing) library for additional information on snapshot testing.

```swift
import PreviewSnapshotsTesting
import XCTest

@testable import ContentModule

final class ContentViewSnapshotTests: XCTestCase {
    func test_snapshots() {
        ContentView_Previews.snapshots.assertSnapshots()
    }

    func test_disabled_snapshots() {
        // `PreviewProvider` can define multiple `PreviewSnapshot` collections to group like tests.
        ContentView_Previews.disabledSnapshots.assertSnapshots()
    }
}
```

### Reproducing the repository snapshots

The checked-in reference images were rendered with Xcode 27.2 (27B52).
For the Mac suites, use macOS 27.0.1 on a 2× display and run `swift test`
for the package or the `PreviewSnapshotsTestApp` scheme for the examples.
For iOS, use the iPhone 17 simulator running iOS 27.2 (24B8117). The snapshots
render at 1× with the Large content size. An iPad simulator can produce different
text pixels at the same image dimensions.

```sh
destination='platform=iOS Simulator,name=iPhone 17,OS=27.2'
xcodebuild test -scheme swiftui-preview-snapshots-Package \
  -destination "$destination" -parallel-testing-enabled NO
xcodebuild test -project Examples/PreviewSnapshotsTestApp.xcodeproj \
  -scheme PreviewSnapshotsTestApp -destination "$destination" -parallel-testing-enabled NO
```

## Installation

Requires a Swift 5.9 or later toolchain (Xcode 15 or later) to resolve
[SnapshotTesting 1.19.7](https://github.com/pointfreeco/swift-snapshot-testing/releases/tag/1.19.7)
or a compatible newer 1.x release. The package builds in Swift 5 language mode;
its deployment targets remain iOS 13, tvOS 13, and macOS 10.15.

### Xcode

 1. From the **File** menu select **Add Package Dependencies…**.
 2. For the catalog workflow, select **Add Local…** and choose this checkout, or use a fork revision containing the catalog products.
 3. Confirm the version and let Xcode resolve the package
 4. Add **PreviewSnapshotsTesting** to the test target. Add **PreviewSnapshots** to each target that declares a named configuration. If all configurations live in tests, both products belong in the test target.

<img alt="screen shot of adding package to Xcode" src=".readme_assets/add_package.png">

### Swift Package Manager

1. Add the package as a dependency in `Package.swift`:

```swift
dependencies: [
    .package(path: "../swiftui-preview-snapshots"),
]
```

2. Add `PreviewSnapshots` and `PreviewSnapshotsTesting` as a dependency of your primary and test targets respectively:

```swift
targets: [
    .target(
        name: "MyGreatApp",
        dependencies: [
            .product(name: "PreviewSnapshots", package: "swiftui-preview-snapshots"),
        ]
    ),
    .testTarget(
        name: "MyGreatAppTests",
        dependencies: [
            "MyGreatApp",
            .product(name: "PreviewSnapshotsTesting", package: "swiftui-preview-snapshots"),
        ]
    )
]
```

## Comparison with Apple's Xcode MCP tools

Compared on November 22, 2026, against Apple's built-in tools in Xcode 27.2
(the locally installed version). This comparison does not cover the separate
third-party XcodeBuildMCP project.

PreviewSnapshots shares named view configurations between the preview canvas
and snapshot assertions. Xcode's MCP tools let coding agents render previews
and operate Xcode. They overlap in visual inspection and can be used together.

| Capability | PreviewSnapshots | Apple's Xcode MCP tools |
| --- | --- | --- |
| Share view states | Explicit named configurations, tuple states, `NamedPreviewState`, and observable objects; the same collection feeds previews and tests. | Renders previews declared in source; does not provide this package's shared configuration/assertion API. |
| Render variants | Batch capture of every state × appearance × text size; custom canvas sizes and SnapshotTesting strategies. | Xcode 27 adds appearance, orientation, and type-size variants, widget timelines, and Live Activity states. |
| Export a component catalog | `SnapshotCatalogGenerator` writes PNGs and a JSON index across multiple components, with 24 variants per state by default. | The cited Apple documentation describes preview rendering, rather than a bulk component catalog format. |
| Choose a render destination | Tests use their selected test destination and strategy; platform-specific strategies are supplied by the caller. | Xcode 27.2's `RenderPreview` lists available destinations and accepts a destination selection. |
| Detect visual regressions | `assertSnapshots` compares each configuration with a saved reference using SnapshotTesting; mismatches fail the test. Supports recording and multiple strategies per configuration. | Preview rendering produces images for inspection. Apple's cited documentation does not describe a built-in reference-image assertion or baseline recording workflow. |
| Automate verification | XCTest tests run with the normal test runner, including CI; no agent connection is required. | Agents can build and run tests, including this library's tests. Xcode 27 also documents an MCP server preview that works without an open workspace. |
| Inspect a running app | Focused on configured views and snapshots; no app interaction or debugger tools. | Xcode 27 adds simulator launch, touch input, screenshots, and debugger/build-setting tools. |

Apple documents variant rendering and the expanded agent tools in the
[Xcode 27 release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27-release-notes),
and destination selection in the
[Xcode 27.2 release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27_2-release-notes).
See [Giving external agents access to Xcode](https://developer.apple.com/documentation/xcode/giving-external-agents-access-to-xcode)
for connection requirements. No live MCP rendering was performed for this comparison.

Use Xcode MCP for an agent's visual feedback while editing. Keep PreviewSnapshots
when you need a repeatable set of view states checked against reviewed baselines
in tests and CI. An agent can run those tests through Xcode MCP; rendering a
preview alone does not execute `assertSnapshots`. This recommendation follows
from the differing workflows above, rather than an MCP integration provided by
this package. Preview and test renderers may produce different pixels, so compare
baselines using a consistent OS, destination, and rendering strategy.

## Acknowledgement

`PreviewSnapshots` drew inspiration from [this talk](https://www.youtube.com/watch?v=tk0HzScvW2M) by Nataliya Patsovska Marmelstein

## License

This library is released under the Apache 2.0 license. See [LICENSE](LICENSE) for details.
