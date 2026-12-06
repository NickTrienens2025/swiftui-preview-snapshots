import Foundation

/// A portable index of captured component images, consumed by the HTML gallery generator.
public struct SnapshotCatalog: Codable, Sendable {
    public struct Entry: Codable, Sendable {
        public let component: String
        public let state: String
        public let variant: SnapshotVariant
        /// A path relative to the directory containing catalog.json.
        public let image: String
        public let width: Double
        public let height: Double
        public let scale: Double
        public let pixelWidth: Int
        public let pixelHeight: Int

        public init(component: String, state: String, variant: SnapshotVariant, image: String,
                    width: Double, height: Double, scale: Double, pixelWidth: Int, pixelHeight: Int) {
            self.component = component
            self.state = state
            self.variant = variant
            self.image = image
            self.width = width
            self.height = height
            self.scale = scale
            self.pixelWidth = pixelWidth
            self.pixelHeight = pixelHeight
        }
    }

    public let formatVersion: Int
    public let platform: String
    public let osVersion: String
    public let device: String
    public var entries: [Entry]

    public init(formatVersion: Int = 1, platform: String, osVersion: String, device: String, entries: [Entry]) {
        self.formatVersion = formatVersion
        self.platform = platform
        self.osVersion = osVersion
        self.device = device
        self.entries = entries
    }
}
