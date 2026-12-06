#if os(iOS)
import Foundation
import PreviewSnapshots
import SnapshotTesting
import SwiftUI
import UIKit

/// Captures component states sequentially on the main actor without recording test baselines.
///
/// Create one generator per export, then call `capture` for each component. A successful
/// capture updates catalog.json atomically. Images from an interrupted capture are not indexed.
@MainActor
public final class SnapshotCatalogGenerator {
    public enum CaptureError: Error, LocalizedError {
        case invalidDirectory
        case invalidSize
        case emptyMatrix
        case duplicateVariants
        case invalidComponentName
        case duplicateComponent(String)
        case invalidStateNames
        case imageEncodingFailed
        case scrollLayoutDidNotConverge
        case captureInProgress

        public var errorDescription: String? {
            switch self {
            case .invalidDirectory: return "The catalog directory must be a local file URL."
            case .invalidSize: return "Image width, height, and scale must be finite and greater than zero."
            case .emptyMatrix: return "Provide at least one state and one variant to capture."
            case .duplicateVariants: return "Each appearance and text size combination must be unique."
            case .invalidComponentName: return "Component names must not be empty."
            case let .duplicateComponent(name): return "The component '\(name)' was already captured by this generator."
            case .invalidStateNames: return "State names must be nonempty and unique within a component."
            case .imageEncodingFailed: return "The rendered image could not be encoded as PNG."
            case .scrollLayoutDidNotConverge: return "Could not fit the full vertical scroll content within the capture canvas."
            case .captureInProgress: return "Await the current capture before starting another component."
            }
        }
    }

    public let directory: URL
    public private(set) var catalog: SnapshotCatalog
    private var isCapturing = false

    public var manifestURL: URL { directory.appendingPathComponent("catalog.json") }

    public init(directory: URL) throws {
        guard directory.isFileURL else { throw CaptureError.invalidDirectory }
        self.directory = directory
        self.catalog = SnapshotCatalog(
            formatVersion: 1,
            platform: "iOS",
            osVersion: UIDevice.current.systemVersion,
            device: ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] ?? UIDevice.current.model,
            entries: []
        )
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// Export every state × variant as a PNG and add it to catalog.json.
    ///
    /// Supply fully configured, deterministic states (including loaded data). Captures
    /// use a fixed canvas in points. With captureFullScroll enabled, its height is a minimum
    /// and vertically scrolling lists expand to fit the current state and text size.
    /// Recreate the generator to begin another export; it doesn't resume an existing manifest.
    @discardableResult
    public func capture<State>(
        _ snapshots: PreviewSnapshots<State>,
        component: String,
        variants: [SnapshotVariant] = SnapshotVariant.all,
        size: CGSize = CGSize(width: 390, height: 844),
        scale: CGFloat = 2,
        captureFullScroll: Bool = false
    ) async throws -> [SnapshotCatalog.Entry] {
        guard !isCapturing else { throw CaptureError.captureInProgress }
        guard !component.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw CaptureError.invalidComponentName
        }
        guard !catalog.entries.contains(where: { $0.component == component }) else {
            throw CaptureError.duplicateComponent(component)
        }
        guard !snapshots.configurations.isEmpty, !variants.isEmpty else { throw CaptureError.emptyMatrix }
        guard Set(variants).count == variants.count else { throw CaptureError.duplicateVariants }
        let names = snapshots.configurations.map(\.name)
        guard names.allSatisfy({ !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }),
              Set(names).count == names.count else { throw CaptureError.invalidStateNames }
        guard size.width.isFinite, size.height.isFinite, scale.isFinite,
              size.width > 0, size.height > 0, scale > 0 else { throw CaptureError.invalidSize }

        isCapturing = true
        defer { isCapturing = false }

        // Generated directories keep arbitrary component/state names out of filesystem paths.
        // A unique run directory also leaves the previous manifest usable until this one is committed.
        let componentDirectory = "images/\(UUID().uuidString.lowercased())"
        let imageDirectory = directory.appendingPathComponent(componentDirectory, isDirectory: true)
        try FileManager.default.createDirectory(at: imageDirectory, withIntermediateDirectories: true)
        var committed = false
        defer {
            if !committed { try? FileManager.default.removeItem(at: imageDirectory) }
        }

        var entries: [SnapshotCatalog.Entry] = []
        for (index, configuration) in snapshots.configurations.enumerated() {
            for variant in variants {
                try Task.checkCancellation()
                let traits = UITraitCollection(traitsFrom: [
                    UITraitCollection(userInterfaceStyle: variant.appearance == .light ? .light : .dark),
                    UITraitCollection(preferredContentSizeCategory: variant.textSize.uiKitCategory),
                    UITraitCollection(displayScale: scale),
                ])
                // Recreate the view for each variant, so local SwiftUI state isn't shared between renders.
                let view = AnyView(snapshots.configure(configuration.state)
                    .environment(\.colorScheme, variant.appearance == .light ? .light : .dark)
                    .environment(\.sizeCategory, variant.textSize.swiftUICategory)
                    .transaction { $0.animation = nil })
                let canvas = captureFullScroll
                    ? try scrollCanvas(for: view, minimum: size, traits: traits)
                    : size
                let strategy = Snapshotting<AnyView, UIImage>.image(
                    layout: .fixed(width: canvas.width, height: canvas.height),
                    traits: traits
                )
                let image: UIImage = await withCheckedContinuation { continuation in
                    strategy.snapshot(view).run { continuation.resume(returning: $0) }
                }
                try Task.checkCancellation()
                guard let data = image.pngData(), let cgImage = image.cgImage else {
                    throw CaptureError.imageEncodingFailed
                }
                let filename = "state-\(index + 1)-\(variant.id).png"
                try data.write(to: imageDirectory.appendingPathComponent(filename), options: .atomic)
                entries.append(SnapshotCatalog.Entry(
                    component: component,
                    state: configuration.name,
                    variant: variant,
                    image: "\(componentDirectory)/\(filename)",
                    width: Double(canvas.width),
                    height: Double(canvas.height),
                    scale: Double(image.scale),
                    pixelWidth: cgImage.width,
                    pixelHeight: cgImage.height
                ))
            }
        }

        var updatedCatalog = catalog
        updatedCatalog.entries.append(contentsOf: entries)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        try encoder.encode(updatedCatalog).write(to: manifestURL, options: .atomic)
        catalog = updatedCatalog
        committed = true
        return entries
    }
    // List estimates offscreen row heights. Expand and remeasure as more rows materialize.
    private func scrollCanvas(for view: AnyView, minimum: CGSize, traits: UITraitCollection) throws -> CGSize {
        let host = UIHostingController(rootView: view)
        let container = UIViewController()
        let window = UIWindow(frame: CGRect(origin: .zero, size: minimum))
        window.rootViewController = container
        container.addChild(host)
        container.setOverrideTraitCollection(traits, forChild: host)
        container.view.addSubview(host.view)
        host.didMove(toParent: container)
        window.isHidden = false
        defer { window.isHidden = true }

        var size = minimum
        for _ in 0..<16 {
            window.frame.size = size
            container.view.frame = window.bounds
            host.view.frame = window.bounds
            window.setNeedsLayout()
            window.layoutIfNeeded()
            host.view.layoutIfNeeded()
            let overflow = verticalOverflow(in: host.view)
            if overflow < 0.5 { return size }
            size.height += ceil(overflow)
            guard size.height.isFinite, size.height * traits.displayScale <= 65_535 else {
                throw CaptureError.scrollLayoutDidNotConverge
            }
        }
        throw CaptureError.scrollLayoutDidNotConverge
    }

    private func verticalOverflow(in view: UIView) -> CGFloat {
        guard !view.isHidden, view.alpha > 0 else { return 0 }
        let childOverflow = view.subviews.map(verticalOverflow).max() ?? 0
        guard let scroll = view as? UIScrollView, scroll.isScrollEnabled else { return childOverflow }
        let insets = scroll.adjustedContentInset
        return max(childOverflow, scroll.contentSize.height + insets.top + insets.bottom - scroll.bounds.height)
    }
}

private extension SnapshotVariant.TextSize {
    var uiKitCategory: UIContentSizeCategory {
        switch self {
        case .extraSmall: return .extraSmall
        case .small: return .small
        case .medium: return .medium
        case .large: return .large
        case .extraLarge: return .extraLarge
        case .extraExtraLarge: return .extraExtraLarge
        case .extraExtraExtraLarge: return .extraExtraExtraLarge
        case .accessibilityMedium: return .accessibilityMedium
        case .accessibilityLarge: return .accessibilityLarge
        case .accessibilityExtraLarge: return .accessibilityExtraLarge
        case .accessibilityExtraExtraLarge: return .accessibilityExtraExtraLarge
        case .accessibilityExtraExtraExtraLarge: return .accessibilityExtraExtraExtraLarge
        }
    }

    var swiftUICategory: ContentSizeCategory {
        switch self {
        case .extraSmall: return .extraSmall
        case .small: return .small
        case .medium: return .medium
        case .large: return .large
        case .extraLarge: return .extraLarge
        case .extraExtraLarge: return .extraExtraLarge
        case .extraExtraExtraLarge: return .extraExtraExtraLarge
        case .accessibilityMedium: return .accessibilityMedium
        case .accessibilityLarge: return .accessibilityLarge
        case .accessibilityExtraLarge: return .accessibilityExtraLarge
        case .accessibilityExtraExtraLarge: return .accessibilityExtraExtraLarge
        case .accessibilityExtraExtraExtraLarge: return .accessibilityExtraExtraExtraLarge
        }
    }
}
#endif
