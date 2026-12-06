import Foundation

/// An appearance and Dynamic Type size to render for every component state in a catalog.
public struct SnapshotVariant: Codable, Hashable, Sendable, Identifiable {
    public enum Appearance: String, Codable, CaseIterable, Sendable {
        case light, dark
    }

    public enum TextSize: String, Codable, CaseIterable, Sendable {
        case extraSmall, small, medium, large, extraLarge, extraExtraLarge, extraExtraExtraLarge
        case accessibilityMedium, accessibilityLarge, accessibilityExtraLarge
        case accessibilityExtraExtraLarge, accessibilityExtraExtraExtraLarge
    }

    public let appearance: Appearance
    public let textSize: TextSize

    public var id: String { "\(appearance.rawValue)-\(textSize.rawValue)" }

    public init(appearance: Appearance, textSize: TextSize) {
        self.appearance = appearance
        self.textSize = textSize
    }

    /// Both appearances at all 12 text sizes: 24 images per state.
    public static let all: [Self] = matrix()

    /// Build a smaller matrix when iterating on a component.
    public static func matrix(
        appearances: [Appearance] = Appearance.allCases,
        textSizes: [TextSize] = TextSize.allCases
    ) -> [Self] {
        appearances.flatMap { appearance in
            textSizes.map { Self(appearance: appearance, textSize: $0) }
        }
    }
}
