---
name: swiftui-component-catalog
description: Set up or review an iOS component catalog that renders named SwiftUI states from app and feature targets using PreviewSnapshots, a simulator XCTest, and an offline HTML gallery.
---

# Render a SwiftUI component catalog

Identify the app's project or workspace, scheme, Swift module names, component owners, and iOS unit-test target. Check the resolved package for `SnapshotCatalogGenerator` and `SnapshotCatalogHTMLGenerator`. This workflow uses the catalog-enabled version of swiftui-preview-snapshots.

Follow the [production setup](references/production-setup.md) for the dependency wiring, capture test, and export commands. Prefer fixtures in the test bundle when only the catalog needs them. Keep fixtures in the owning UI module if the preview canvas already shares them. Reuse real components with deterministic data and their required environment and resources.

Use one capture test and one generator when the modules can be imported into the same test process. Give each component a module-qualified name and await its capture before starting the next. For separate app executables, run their hosted tests individually and keep one artifact per host.

Verify the selected test passed, extract its gallery, check the expected component/state/variant count, and open representative light, dark, and large-text captures. Report the tested scheme and simulator, artifact location, and any component that could not render. Preserve the app's normal release dependency graph.
