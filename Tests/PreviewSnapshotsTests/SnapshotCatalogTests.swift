import Foundation
import PreviewSnapshots
@testable import PreviewSnapshotsTesting
import SwiftUI
import XCTest
#if os(iOS)
import UIKit
#endif

final class SnapshotCatalogTests: XCTestCase {
    func test_defaultMatrixIncludesEveryAppearanceAndTextSize() {
        XCTAssertEqual(SnapshotVariant.all.count, 24)
        XCTAssertEqual(Set(SnapshotVariant.all).count, 24)
        XCTAssertEqual(Set(SnapshotVariant.all.map(\.textSize)).count, 12)
        XCTAssertEqual(Set(SnapshotVariant.all.map(\.appearance)), [.light, .dark])
    }

    func test_customMatrixAndManifestRoundTrip() throws {
        let variants = SnapshotVariant.matrix(textSizes: [.large, .accessibilityExtraExtraExtraLarge])
        XCTAssertEqual(variants.count, 4)
        let catalog = SnapshotCatalog(
            formatVersion: 1, platform: "iOS", osVersion: "27.2", device: "iPhone",
            entries: [.init(component: "Card", state: "Loaded", variant: variants[0],
                            image: "images/card.png", width: 100, height: 50, scale: 2,
                            pixelWidth: 200, pixelHeight: 100)]
        )
        let decoded = try JSONDecoder().decode(SnapshotCatalog.self, from: JSONEncoder().encode(catalog))
        XCTAssertEqual(decoded.entries.first?.variant, variants[0])
        XCTAssertEqual(decoded.entries.first?.image, "images/card.png")
        XCTAssertEqual(decoded.entries.first?.pixelWidth, 200)
    }

    #if os(iOS)
    @MainActor
    func test_captureExportsStateMatrixAndMultipleComponents() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let generator = try SnapshotCatalogGenerator(directory: directory)
        let snapshots = PreviewSnapshots<String>(configurations: [
            .init(name: "Short / message", state: "Hello"),
            .init(name: "Long message", state: "Hello, component catalog!"),
        ]) { message in
            Text(message).font(.body).padding()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(UIColor.systemBackground))
        }
        let variants = SnapshotVariant.matrix(textSizes: [.large, .accessibilityExtraExtraExtraLarge])
        let entries = try await generator.capture(snapshots, component: "Messages / text", variants: variants,
                                                  size: CGSize(width: 160, height: 200), scale: 1)
        XCTAssertEqual(entries.count, 8)
        XCTAssertEqual(Set(entries.map(\.image)).count, 8)
        for entry in entries {
            let imageURL = directory.appendingPathComponent(entry.image)
            let image = try XCTUnwrap(UIImage(contentsOfFile: imageURL.path))
            XCTAssertEqual(image.cgImage?.width, 160)
            XCTAssertEqual(image.cgImage?.height, 200)
            XCTAssertEqual(entry.pixelWidth, 160)
            XCTAssertEqual(entry.pixelHeight, 200)
        }
        // Verify actual variant rendering, rather than just filenames or metadata.
        let light = try Data(contentsOf: directory.appendingPathComponent(entries[0].image))
        let largeText = try Data(contentsOf: directory.appendingPathComponent(entries[1].image))
        let dark = try Data(contentsOf: directory.appendingPathComponent(entries[2].image))
        XCTAssertNotEqual(light, dark)
        XCTAssertNotEqual(light, largeText)

        try await generator.capture(snapshots, component: "Other component", variants: [variants[0]],
                                    size: CGSize(width: 80, height: 100), scale: 2)
        let manifest = try JSONDecoder().decode(SnapshotCatalog.self, from: Data(contentsOf: generator.manifestURL))
        XCTAssertEqual(manifest.entries.count, 10)
        XCTAssertEqual(Set(manifest.entries.map(\.component)).count, 2)
        XCTAssertEqual(manifest.entries.last?.pixelWidth, 160)
    }

    @MainActor
    func test_invalidInputsDoNotCommitManifest() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let generator = try SnapshotCatalogGenerator(directory: directory)
        let snapshots = PreviewSnapshots(configurations: [.init(name: "One", state: "Hello")]) { Text($0) }
        do {
            try await generator.capture(snapshots, component: "Text", variants: [])
            XCTFail("Expected an empty matrix to be rejected")
        } catch SnapshotCatalogGenerator.CaptureError.emptyMatrix { }
        do {
            try await generator.capture(snapshots, component: "Text", variants: [SnapshotVariant.all[0], SnapshotVariant.all[0]])
            XCTFail("Expected duplicate variants to be rejected")
        } catch SnapshotCatalogGenerator.CaptureError.duplicateVariants { }
        let duplicateStates = PreviewSnapshots(configurations: [
            .init(name: "Duplicate", state: "A"), .init(name: "Duplicate", state: "B"),
        ]) { Text($0) }
        do {
            try await generator.capture(duplicateStates, component: "Text")
            XCTFail("Expected duplicate state names to be rejected")
        } catch SnapshotCatalogGenerator.CaptureError.invalidStateNames { }
        XCTAssertFalse(FileManager.default.fileExists(atPath: generator.manifestURL.path))
    }
    #endif
}
