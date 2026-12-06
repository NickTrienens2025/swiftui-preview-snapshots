import Foundation

/// Builds an offline gallery using a catalog's existing PNG images.
public enum SnapshotCatalogHTMLGenerator {
    public enum GenerationError: Error, LocalizedError {
        case invalidDirectory
        case unsupportedVersion(Int)
        case invalidEntry(Int, String)
        case missingTemplate

        public var errorDescription: String? {
            switch self {
            case .invalidDirectory: return "The catalog directory must be a local file URL."
            case let .unsupportedVersion(version): return "Unsupported catalog format version: \(version). Expected version 1."
            case let .invalidEntry(index, reason): return "Catalog entry \(index): \(reason)"
            case .missingTemplate: return "The bundled HTML gallery template is missing."
            }
        }
    }

    /// Read catalog.json, validate the referenced images, and atomically write index.html.
    ///
    /// The manifest is embedded in the HTML, so the gallery opens directly from disk
    /// without fetching JSON or loading external scripts, styles, or fonts. Keep the
    /// generated HTML alongside catalog.json and the images directory when sharing it.
    @discardableResult
    public static func generate(in directory: URL, title: String = "Component catalog") throws -> URL {
        guard directory.isFileURL else { throw GenerationError.invalidDirectory }
        let directory = directory.standardizedFileURL.resolvingSymlinksInPath()
        let data = try Data(contentsOf: directory.appendingPathComponent("catalog.json"))
        let catalog = try JSONDecoder().decode(SnapshotCatalog.self, from: data)
        try validate(catalog, in: directory)
        let document = try html(for: catalog, title: title)
        let destination = directory.appendingPathComponent("index.html")
        try Data(document.utf8).write(to: destination, options: .atomic)
        return destination
    }

    private struct Identity: Hashable {
        let component: String
        let state: String
        let variant: SnapshotVariant
    }

    private static func validate(_ catalog: SnapshotCatalog, in directory: URL) throws {
        guard catalog.formatVersion == 1 else { throw GenerationError.unsupportedVersion(catalog.formatVersion) }
        var identities = Set<Identity>()
        for (offset, entry) in catalog.entries.enumerated() {
            let index = offset + 1
            guard !entry.component.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !entry.state.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw GenerationError.invalidEntry(index, "Component and state names must not be empty.")
            }
            guard identities.insert(Identity(component: entry.component, state: entry.state, variant: entry.variant)).inserted else {
                throw GenerationError.invalidEntry(index, "Duplicate component/state/variant combination.")
            }
            guard entry.width.isFinite, entry.height.isFinite, entry.scale.isFinite,
                  entry.width > 0, entry.height > 0, entry.scale > 0,
                  entry.pixelWidth > 0, entry.pixelHeight > 0 else {
                throw GenerationError.invalidEntry(index, "Image dimensions and scale must be finite and greater than zero.")
            }
            guard !entry.image.isEmpty, !entry.image.hasPrefix("/"), !entry.image.contains("\\"),
                  !entry.image.split(separator: "/").contains("..") else {
                throw GenerationError.invalidEntry(index, "Image must be a relative path inside the catalog.")
            }
            let image = directory.appendingPathComponent(entry.image).standardizedFileURL.resolvingSymlinksInPath()
            guard image.pathComponents.count > directory.pathComponents.count,
                  image.pathComponents.starts(with: directory.pathComponents) else {
                throw GenerationError.invalidEntry(index, "Image resolves outside the catalog.")
            }
            var isDirectory: ObjCBool = false
            guard image.pathExtension.lowercased() == "png",
                  FileManager.default.fileExists(atPath: image.path, isDirectory: &isDirectory), !isDirectory.boolValue else {
                throw GenerationError.invalidEntry(index, "Missing PNG image: \(entry.image)")
            }
        }
    }

    private static func html(for catalog: SnapshotCatalog, title: String) throws -> String {
        guard let templateURL = Bundle.module.url(forResource: "catalog", withExtension: "html") else {
            throw GenerationError.missingTemplate
        }
        let template = try String(contentsOf: templateURL, encoding: .utf8)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let payload = String(decoding: try encoder.encode(catalog), as: UTF8.self)
            .replacingOccurrences(of: "<", with: "\\u003c")
            .replacingOccurrences(of: ">", with: "\\u003e")
            .replacingOccurrences(of: "&", with: "\\u0026")
        let escapedTitle = title.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&#39;")
        let replacements = ["@@TITLE@@": escapedTitle, "@@CATALOG@@": payload]
        // Replace original template markers in one pass; labels containing markers stay literal.
        let result = NSMutableString(string: template)
        let markers = try NSRegularExpression(pattern: "@@(?:TITLE|CATALOG)@@")
        for match in markers.matches(in: template, range: NSRange(template.startIndex..., in: template)).reversed() {
            let marker = (template as NSString).substring(with: match.range)
            if let replacement = replacements[marker] {
                result.replaceCharacters(in: match.range, with: replacement)
            }
        }
        return result as String
    }
}
