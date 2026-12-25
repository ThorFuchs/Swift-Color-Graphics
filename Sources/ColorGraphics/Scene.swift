// SPDX-License-Identifier: Apache-2.0
import ColorGraphicsCore

/// How a shape is filled.
public enum SceneFill: Hashable, Sendable {
    case none
    /// An sRGB colour, `#RRGGBB`.
    case color(String)
    /// The unavailable marker: a hatched fill that can't be mistaken for a colour.
    case unavailable
    /// A linear gradient across the shape's bounding box.
    case gradient(SceneGradient)
}

/// A linear gradient whose stops interpolate in encoded sRGB, as SVG does.
/// A path in another model is approximated with extra stops by the projection,
/// which records the approximation as a diagnostic.
public struct SceneGradient: Hashable, Sendable {
    public struct Stop: Hashable, Sendable {
        /// 0…1 along the gradient.
        public var offset: Double
        /// `#RRGGBB`.
        public var color: String
    }

    public var vertical: Bool
    public var stops: [Stop]
}

public struct SceneStroke: Hashable, Sendable {
    public var color: String
    public var opacity: Double
    public var width: Double
    public var dash: [Double]

    public init(color: String, opacity: Double = 1, width: Double = 1, dash: [Double] = []) {
        self.color = color
        self.opacity = opacity
        self.width = width
        self.dash = dash
    }
}

public struct SceneRect: Hashable, Sendable {
    public var x, y, width, height: Double
    public var cornerRadius: Double
    public var fill: SceneFill
    public var stroke: SceneStroke?
}

public enum TextAnchor: String, Hashable, Sendable { case start, middle, end }

public struct SceneText: Hashable, Sendable {
    /// Position of the baseline.
    public var x, y: Double
    public var text: String
    public var size: Double
    public var bold: Bool
    public var anchor: TextAnchor
    public var color: String
    /// An outline in the page colour under the glyphs, for text drawn over lines.
    public var halo = false
}

public struct SceneLine: Hashable, Sendable {
    public var x1, y1, x2, y2: Double
    public var stroke: SceneStroke
}

/// A group with identity and metadata, such as one swatch or one role.
public struct SceneGroup: Hashable, Sendable {
    /// A stable ID, unique in the scene, such as `swatch-2-ocean`.
    public var id: String
    /// Textual alternative of the group.
    public var title: String?
    /// Machine-readable metadata in a fixed order, such as `swatch-id`, `hex`, `role`.
    public var metadata: [Metadata]
    public var children: [SceneElement]

    public struct Metadata: Hashable, Sendable {
        public var key: String
        public var value: String
        public init(_ key: String, _ value: String) {
            self.key = key
            self.value = value
        }
    }
}

public enum PathCommand: Hashable, Sendable {
    case move(Double, Double)
    case line(Double, Double)
    /// A circular arc of radius `r` to (`x`, `y`).
    case arc(r: Double, large: Bool, sweep: Bool, x: Double, y: Double)
    case close
}

public struct ScenePath: Hashable, Sendable {
    public var commands: [PathCommand]
    public var fill: SceneFill
    public var stroke: SceneStroke?
}

public struct SceneCircle: Hashable, Sendable {
    public var cx, cy, r: Double
    public var fill: SceneFill
    public var stroke: SceneStroke?
}

public indirect enum SceneElement: Hashable, Sendable {
    case rect(SceneRect)
    case path(ScenePath)
    case circle(SceneCircle)
    case text(SceneText)
    case line(SceneLine)
    case group(SceneGroup)
}

/// What a scene was made from and how. Belongs in every cache key.
public struct SceneReceipt: Hashable, Sendable {
    /// The engine and its output version.
    public var engineVersion: String
    public var profile: String
    /// Swift-Color's colour reference, such as `xyz-d50.bradford.v1`.
    public var colorReference: String
    public var outputProfile: String
    public var fontProfile: String
    public var unit: ColorFrame.Unit
}

/// An immutable, passive drawing of one colour graphic.
public struct ColorScene: Hashable, Sendable {
    public var width: Double
    public var height: Double
    /// A one-line textual alternative.
    public var title: String
    /// Every swatch and role in reading order, as text.
    public var summary: String
    public var elements: [SceneElement]
    /// Warnings and notes from resolution and layout.
    public var diagnostics: [ColorDiagnostic]
    public var receipt: SceneReceipt
    /// The colours of the sheet, which the renderers use for the page and the marker of unavailable colours.
    public var sheet = SheetColors.light
}
