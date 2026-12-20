// SPDX-License-Identifier: Apache-2.0
import ColorKit
import Foundation

/// The explicit sRGB codec of the engine.
///
/// Colour identity and equality belong to Swift-Color (`ColorKit.Color`,
/// stored in XYZ-D50). This codec only reads the admitted source encoding,
/// sRGB components in 0…1 and `#rrggbb`, and writes the sRGB output of the
/// initial display profile. It never clamps: a colour outside sRGB is an
/// ``ColorDiagnostic/Code/outOfGamut`` error.
public enum SRGBCodec {
    /// The output profile every scene is drawn for.
    public static let outputProfile = "srgb"

    /// A colour from exactly three finite sRGB components in 0…1.
    public static func color(components: [Double], at path: String = "") throws(ColorGraphicsError) -> Color {
        guard components.count == 3 else {
            throw ColorGraphicsError(.invalidComponent, at: path, "sRGB needs exactly three components, got \(components.count)")
        }
        for (i, c) in components.enumerated() where !(c.isFinite && c >= 0 && c <= 1) {
            throw ColorGraphicsError(.invalidComponent, at: "\(path)/\(i)", "sRGB component \(c) is outside 0…1")
        }
        return .srgb(components[0], components[1], components[2])
    }

    /// Parses `#rrggbb` (six hexadecimal digits, either case).
    public static func color(hex: String, at path: String = "") throws(ColorGraphicsError) -> Color {
        let digits = hex.hasPrefix("#") ? hex.dropFirst() : Substring(hex)
        guard digits.count == 6, digits.allSatisfy(\.isHexDigit), let c = Color(hex: "#" + digits) else {
            throw ColorGraphicsError(.invalidValue, at: path, "\"\(hex)\" is not a #rrggbb sRGB value")
        }
        return c
    }

    /// The colour's encoded sRGB output: components, 8-bit channels and hex.
    public static func encode(_ color: Color, at path: String = "") throws(ColorGraphicsError) -> SRGBValue {
        let components: [Double]
        do {
            components = try color.encoded(in: .srgb)
        } catch {
            throw ColorGraphicsError(.outOfGamut, at: path, "the colour is outside the sRGB output profile")
        }
        return value(color: color, components: components)
    }

    /// Output of already encoded components, without a further round trip.
    public static func value(color: Color, components: [Double]) -> SRGBValue {
        // Snap to 1e-6 of a step first, so XYZ round-trip noise (~1e-13)
        // cannot move an exact half step such as 127.5 across the boundary.
        let bytes = components.map { UInt8((($0 * 255 * 1e6).rounded() / 1e6).rounded(.toNearestOrEven)) }
        let hex = "#" + bytes.map { b in
            let s = String(b, radix: 16, uppercase: true)
            return s.count == 1 ? "0" + s : s
        }.joined()
        return SRGBValue(color: color, components: components, bytes: bytes, hex: hex)
    }
}

/// A colour together with its encoded sRGB output.
public struct SRGBValue: Hashable, Sendable {
    /// The colour, as Swift-Color stores it.
    public let color: Color
    /// Encoded sRGB components in 0…1.
    public let components: [Double]
    /// The components rounded to 8 bits.
    public let bytes: [UInt8]
    /// Upper-case `#RRGGBB`.
    public let hex: String

    /// `rgb(31, 82, 135)`.
    public var rgbText: String { "rgb(\(bytes[0]), \(bytes[1]), \(bytes[2]))" }
}

/// How a paint layer is composited over its backdrop.
public enum CompositingSpace: String, Hashable, Sendable, Codable {
    /// Source-over on encoded sRGB components, as CSS and SVG renderers do by default.
    case srgbEncoded = "srgb-encoded"
    /// Source-over on linear-light sRGB components.
    case srgbLinear = "srgb-linear"
}

/// A colour painted with an opacity over a backdrop colour.
///
/// Opacity belongs to paint, not to colour, so a preview is a separate value:
/// the colour itself stays unchanged and only the composite is new.
public struct PaintPreview: Hashable, Sendable {
    public let color: Color
    public let opacity: Double
    public let backdrop: Color
    public let compositing: CompositingSpace

    public init(color: Color, opacity: Double, backdrop: Color,
                compositing: CompositingSpace = .srgbEncoded) throws(ColorGraphicsError) {
        guard opacity.isFinite, opacity >= 0, opacity <= 1 else {
            throw ColorGraphicsError(.invalidValue, at: "/opacity", "opacity \(opacity) is outside 0…1")
        }
        self.color = color
        self.opacity = opacity
        self.backdrop = backdrop
        self.compositing = compositing
    }

    /// The opaque colour a viewer sees, encoded for sRGB output.
    public func composite() throws(ColorGraphicsError) -> SRGBValue {
        let top = try SRGBCodec.encode(color, at: "/color").components
        let bottom = try SRGBCodec.encode(backdrop, at: "/backdrop").components
        let mixed: [Double]
        switch compositing {
        case .srgbEncoded:
            mixed = zip(top, bottom).map { opacity * $0 + (1 - opacity) * $1 }
        case .srgbLinear:
            mixed = zip(top, bottom).map { t, b in
                Self.encodeLinear(opacity * Self.decodeLinear(t) + (1 - opacity) * Self.decodeLinear(b))
            }
        }
        let clamped = mixed.map { min(1, max(0, $0)) }
        return SRGBCodec.value(color: try SRGBCodec.color(components: clamped), components: clamped)
    }

    // IEC 61966-2-1 transfer functions with the CSS Color 4 thresholds.
    static func decodeLinear(_ u: Double) -> Double {
        u <= 0.04045 ? u / 12.92 : pow((u + 0.055) / 1.055, 2.4)
    }

    static func encodeLinear(_ l: Double) -> Double {
        l <= 0.0031308 ? l * 12.92 : 1.055 * pow(l, 1 / 2.4) - 0.055
    }
}
