import Foundation
import PreviewSnapshotsCatalog
import XCTest

final class SnapshotCatalogHTMLGeneratorTests: XCTestCase {
    private let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)

    override func setUpWithError() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try FileManager.default.removeItem(at: directory)
    }

    private func entry(component: String = "MessageCard", state: String = "Loaded",
                       image: String = "images/message #1.png", width: Double = 390) -> SnapshotCatalog.Entry {
        .init(component: component, state: state, variant: .init(appearance: .light, textSize: .large),
              image: image, width: width, height: 400, scale: 2, pixelWidth: 780, pixelHeight: 800)
    }

    private func write(_ entries: [SnapshotCatalog.Entry], version: Int = 1, createImages: Bool = true) throws {
        let catalog = SnapshotCatalog(formatVersion: version, platform: "iOS", osVersion: "27.2",
                                      device: "iPhone", entries: entries)
        try JSONEncoder().encode(catalog).write(to: directory.appendingPathComponent("catalog.json"))
        if createImages {
            for entry in entries {
                let image = directory.appendingPathComponent(entry.image)
                try FileManager.default.createDirectory(at: image.deletingLastPathComponent(), withIntermediateDirectories: true)
                try Data([0x89, 0x50, 0x4e, 0x47]).write(to: image)
            }
        }
    }

    func test_embeddedManifestPreservesLabelsAndEscapesHTML() throws {
        let component = "Profile </script><img src=x onerror=alert(1)> @@TITLE@@"
        let state = "Emoji 🪷 & \"quoted\" / all"
        try write([entry(component: component, state: state)])
        let url = try SnapshotCatalogHTMLGenerator.generate(in: directory, title: "UI <Library> & @@CATALOG@@")
        let html = try String(contentsOf: url, encoding: .utf8)
        XCTAssertTrue(html.contains("<title>UI &lt;Library&gt; &amp; @@CATALOG@@</title>"))
        XCTAssertFalse(html.contains("</script><img src=x"))
        let opening = try XCTUnwrap(html.range(of: "<script id=\"catalog-data\" type=\"application/json\">"))
        let closing = try XCTUnwrap(html.range(of: "</script>", range: opening.upperBound..<html.endIndex))
        let embedded = Data(html[opening.upperBound..<closing.lowerBound].utf8)
        let decoded = try JSONDecoder().decode(SnapshotCatalog.self, from: embedded)
        XCTAssertEqual(decoded.entries.first?.component, component)
        XCTAssertEqual(decoded.entries.first?.state, state)
        XCTAssertEqual(decoded.entries.first?.image, "images/message #1.png")
    }

    func test_emptyCatalogGeneratesAnEmptyGallery() throws {
        try write([])
        let result = try SnapshotCatalogHTMLGenerator.generate(in: directory)
        XCTAssertTrue(FileManager.default.fileExists(atPath: result.path))
        let html = try String(contentsOf: result, encoding: .utf8)
        XCTAssertTrue(html.contains("No components captured yet"))
        XCTAssertTrue(html.contains("\"entries\":[]"))
    }

    func test_missingImageLeavesExistingGalleryIntact() throws {
        try write([entry()], createImages: false)
        let oldGallery = directory.appendingPathComponent("index.html")
        try Data("previous gallery".utf8).write(to: oldGallery)
        XCTAssertThrowsError(try SnapshotCatalogHTMLGenerator.generate(in: directory))
        XCTAssertEqual(try String(contentsOf: oldGallery, encoding: .utf8), "previous gallery")
    }

    func test_rejectsTraversalAndExternalSymlinks() throws {
        try write([entry(image: "../outside.png")], createImages: false)
        XCTAssertThrowsError(try SnapshotCatalogHTMLGenerator.generate(in: directory))

        let external = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).png")
        try Data([0x89, 0x50, 0x4e, 0x47]).write(to: external)
        defer { try? FileManager.default.removeItem(at: external) }
        try FileManager.default.createSymbolicLink(at: directory.appendingPathComponent("linked.png"), withDestinationURL: external)
        try write([entry(image: "linked.png")], createImages: false)
        XCTAssertThrowsError(try SnapshotCatalogHTMLGenerator.generate(in: directory))
    }

    func test_rejectsDuplicateCapturesAndUnsupportedVersions() throws {
        try write([entry(), entry()])
        XCTAssertThrowsError(try SnapshotCatalogHTMLGenerator.generate(in: directory))
        try write([entry()], version: 2)
        XCTAssertThrowsError(try SnapshotCatalogHTMLGenerator.generate(in: directory)) { error in
            guard case SnapshotCatalogHTMLGenerator.GenerationError.unsupportedVersion(2) = error else {
                return XCTFail("Unexpected error: \(error)")
            }
        }
    }

    func test_rejectsInvalidDimensionsAndRemoteDirectory() throws {
        try write([entry(width: -1)])
        XCTAssertThrowsError(try SnapshotCatalogHTMLGenerator.generate(in: directory))
        let remote = try XCTUnwrap(URL(string: "https://example.com/catalog"))
        XCTAssertThrowsError(try SnapshotCatalogHTMLGenerator.generate(in: remote))
    }
}
