// SPDX-License-Identifier: Apache-2.0
import ColorKit
import Foundation

// Inputs of CG02B (proportion strip) and CG03 (gradients, grid, tone scale,
// hue wheel, hue spectrum), as in Design/Declarations.md §2–3 and
// Design/Derived-Inputs-R1.md §2–3.

public enum Orientation: String, Hashable, Sendable, CaseIterable {
    case horizontal, vertical
}

/// How a gradient interpolates between stops. Both are explicit; there is no default model.
public enum GradientInterpolation: String, Hashable, Sendable, CaseIterable {
    /// Linear in encoded sRGB components (what SVG and CSS do by default).
    case srgbEncoded = "srgb-encoded"
    /// Linear in linear-light sRGB components, re-encoded for output.
    case srgbLinear = "srgb-linear"
}

public struct GradientStopRef: Hashable, Sendable {
    public var position: Double
    public var swatch: String
    public init(position: Double, swatch: String) {
        self.position = position
        self.swatch = swatch
    }
}

/// A colour path over the parameter domain [0, 1].
public struct GradientInput: Hashable, Sendable {
    public var interpolation: GradientInterpolation
    /// Strictly increasing, first at 0 and last at 1.
    public var stops: [GradientStopRef]
    public init(interpolation: GradientInterpolation, stops: [GradientStopRef]) {
        self.interpolation = interpolation
        self.stops = stops
    }
}

/// Where discrete gradient samples are taken.
public enum SampleRule: Hashable, Sendable {
    /// `count` positions i / (count − 1), both endpoints included.
    case uniformEndpoints
    /// Explicit, strictly increasing positions in [0, 1].
    case explicit([Double])
}

/// Colours already assigned to cells. `nil` is an explicit missing cell.
public struct GridInput: Hashable, Sendable {
    public var cells: [[String?]]
    public var rowKeys: [String]
    public var columnKeys: [String]
    public init(cells: [[String?]], rowKeys: [String], columnKeys: [String]) {
        self.cells = cells
        self.rowKeys = rowKeys
        self.columnKeys = columnKeys
    }
}

public struct ToneStep: Hashable, Sendable {
    public var index: Double
    public var swatch: String
    public init(index: Double, swatch: String) {
        self.index = index
        self.swatch = swatch
    }
}

/// A named family of tones with author-defined keys. The key is a label,
/// not a measurement; steps are drawn equally spaced.
public struct ToneScaleInput: Hashable, Sendable {
    public var family: String
    public var indexMeaning: String
    public var steps: [ToneStep]
    public init(family: String, indexMeaning: String, steps: [ToneStep]) {
        self.family = family
        self.indexMeaning = indexMeaning
        self.steps = steps
    }
}

/// An author-supplied annotation between two swatches of a hue wheel. Not
/// a harmony claim.
public struct HueRelation: Hashable, Sendable {
    public var from: String
    public var to: String
    public var label: String
    public init(from: String, to: String, label: String) {
        self.from = from
        self.to = to
        self.label = label
    }
}

public struct HueWheelInput: Hashable, Sendable {
    public var swatches: [String]
    public var relations: [HueRelation]
    public init(swatches: [String], relations: [HueRelation] = []) {
        self.swatches = swatches
        self.relations = relations
    }
}

public enum RadialPolicy: String, Hashable, Sendable, CaseIterable {
    /// Every chromatic swatch on one ring.
    case constantRing
    /// Distance from the centre is HSL saturation.
    case saturation
}

public enum NeutralPolicy: String, Hashable, Sendable, CaseIterable {
    /// Achromatic swatches (no hue) sit in the centre.
    case center
    /// Achromatic swatches are listed beside the wheel.
    case separateList
}

/// What the shares of a proportion strip mean.
public enum ProportionBasis: Hashable, Sendable {
    /// An author's target allocation, such as a usage guideline. Not a measurement.
    case authorTarget(label: String)
    /// A measured image population, as recorded by the caller. The image and
    /// extraction are not re-run by this engine (CG03B).
    case imagePopulation(ImagePopulation)
}

public struct ImagePopulation: Hashable, Sendable {
    public var imageID: String
    public var algorithm: String
    public var algorithmVersion: String
    /// `fullImage` or the rectangle as text.
    public var region: String
    /// nil for the full image.
    public var pixelRegion: PixelRegion?
    public var minimumAlpha: Int
    /// Such as `allPixels`.
    public var sampling: String
    public var workingSpace: String
}

public struct ProportionEntry: Hashable, Sendable {
    public var swatch: String
    public var weight: Double
    public init(swatch: String, weight: Double) {
        self.swatch = swatch
        self.weight = weight
    }
}

/// Shares of a common denominator. Entries plus residual must equal the
/// denominator; nothing is renormalised.
public struct ProportionInput: Hashable, Sendable {
    public var basis: ProportionBasis
    public var denominator: Double
    public var entries: [ProportionEntry]
    public var residual: Double
    public init(basis: ProportionBasis, denominator: Double, entries: [ProportionEntry], residual: Double) {
        self.basis = basis
        self.denominator = denominator
        self.entries = entries
        self.residual = residual
    }
}

public enum EndPolicy: String, Hashable, Sendable, CaseIterable {
    case includeBoth, excludeFinal
}

public enum HueSampling: Hashable, Sendable {
    case discrete(count: Int, endPolicy: EndPolicy)
    case continuous
}

/// A generated interval of HSL hues at fixed saturation and lightness.
/// Digital hue order, not a physical spectrum.
public struct HueSpectrumInput: Hashable, Sendable {
    public var startHue: Double
    /// Signed; negative runs backwards. Magnitude in (0, 360].
    public var spanDegrees: Double
    public var saturation: Double
    public var lightness: Double
    public var sampling: HueSampling

    public var isFullTurn: Bool { abs(spanDegrees) == 360 }
}

public enum SpectrumLayout: String, Hashable, Sendable, CaseIterable {
    case swatchStrip, ring, rainbowArc
}

// MARK: - HSL

/// HSL coordinates of an encoded sRGB colour (CSS Color 4 §7). A coordinate
/// projection for hue wheels and spectra, not a colour space of Swift-Color.
public struct HSLCoordinates: Hashable, Sendable {
    /// Degrees in [0, 360); nil when the hue is powerless (achromatic).
    public let hue: Double?
    public let saturation: Double
    public let lightness: Double

    /// Channels closer than this are treated as equal (achromatic).
    static let achromaticTolerance = 1e-9

    public init(encodedSRGB c: [Double]) {
        let r = c[0], g = c[1], b = c[2]
        let maxC = max(r, g, b), minC = min(r, g, b), d = maxC - minC
        let l = (maxC + minC) / 2
        lightness = l
        guard d > Self.achromaticTolerance else {
            hue = nil
            saturation = 0
            return
        }
        saturation = (l == 0 || l == 1) ? 0 : d / (1 - abs(2 * l - 1))
        var h: Double
        switch maxC {
        case r: h = (g - b) / d + (g < b ? 6 : 0)
        case g: h = (b - r) / d + 2
        default: h = (r - g) / d + 4
        }
        h *= 60
        hue = h >= 360 ? h - 360 : h
    }

    /// Encoded sRGB components of an HSL coordinate (CSS Color 4 `hslToRgb`).
    public static func encodedSRGB(hue: Double, saturation s: Double, lightness l: Double) -> [Double] {
        var h = hue.truncatingRemainder(dividingBy: 360)
        if h < 0 { h += 360 }
        func f(_ n: Double) -> Double {
            let k = (n + h / 30).truncatingRemainder(dividingBy: 12)
            let a = s * min(l, 1 - l)
            return l - a * max(-1, min(k - 3, 9 - k, 1))
        }
        return [f(0), f(8), f(4)].map { min(1, max(0, $0)) }
    }

    /// The hue normalised to [0, 360).
    public static func normalized(_ hue: Double) -> Double {
        var h = hue.truncatingRemainder(dividingBy: 360)
        if h < 0 { h += 360 }
        return h == 360 ? 0 : h
    }
}

// MARK: - Resolved forms

/// A gradient with resolved stop colours.
public struct ResolvedGradient: Hashable, Sendable {
    public struct Stop: Hashable, Sendable {
        public let position: Double
        public let swatch: ResolvedSwatch
        public var value: SRGBValue { swatch.appearance.value! }
    }

    public let interpolation: GradientInterpolation
    public let stops: [Stop]
    /// Swift-Color's gradient that does the interpolation.
    public let path: ColorGradient

    /// The sRGB output at parameter `t` in [0, 1].
    public func value(at t: Double) throws(ColorGraphicsError) -> SRGBValue {
        try SRGBCodec.encode(path.sample(at: t).color, at: "/input/stops")
    }
}

public struct GradientSample: Hashable, Sendable {
    public let position: Double
    public let value: SRGBValue
}

public struct ResolvedToneStep: Hashable, Sendable {
    public let index: Double
    public let swatch: ResolvedSwatch
}

/// A swatch placed on a hue wheel; `hsl.hue` is nil for achromatic swatches.
public struct HueEntry: Hashable, Sendable {
    public let swatch: ResolvedSwatch
    public let hsl: HSLCoordinates
}

public struct ResolvedShare: Hashable, Sendable {
    public let swatch: ResolvedSwatch
    public let weight: Double
}

public struct HueSample: Hashable, Sendable {
    /// Unnormalised hue along the interval (start + span · t).
    public let hue: Double
    public let t: Double
    public let value: SRGBValue
}

/// Number text for labels and metadata: up to `digits` decimals, no trailing zeros.
public func formatNumber(_ v: Double, digits: Int = 3) -> String {
    let scale = pow(10, Double(digits))
    let r = (v * scale).rounded() / scale
    if r == r.rounded(), abs(r) < 1e15 { return String(Int(r)) }
    var s = String(format: "%.\(digits)f", r)
    while s.hasSuffix("0") { s.removeLast() }
    if s.hasSuffix(".") { s.removeLast() }
    return s
}
