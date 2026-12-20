// SPDX-License-Identifier: Apache-2.0
import ColorKit
import Foundation

// CG05: colour-vision preview (Design/Derived-Inputs-R1.md §5).

/// An anomalous trichromacy simulated by the model.
public enum VisionDeficiency: String, Hashable, Sendable, CaseIterable {
    case protan, deutan, tritan

    public var label: String {
        switch self {
        case .protan: "Protanomaly"
        case .deutan: "Deuteranomaly"
        case .tritan: "Tritanomaly"
        }
    }
}

/// One row of a vision preview: the original colours or a simulated mode.
public enum VisionMode: Hashable, Sendable {
    case original
    /// Severity 0…1 in steps of 0.1, as tabulated by the model.
    case simulated(VisionDeficiency, severity: Double)

    public var label: String {
        switch self {
        case .original: "Original"
        case .simulated(let d, _): d.label
        }
    }

    public var severityText: String? {
        guard case .simulated(_, let s) = self else { return nil }
        return "severity \(formatNumber(s, digits: 1))"
    }
}

/// The Machado, Oliveira and Fernandes (2009) physiologically based model of
/// colour-vision deficiency: a 3×3 matrix per deficiency and severity,
/// applied to linear-light sRGB. A modelled approximation for one standard
/// observer, never how every observer sees and no clinical assessment.
public enum MachadoModel {
    public static let id = "machado-oliveira-fernandes-2009"
    public static let revision = "reference-paper-2009"
    public static let reference = "Machado, Oliveira, Fernandes 2009, IEEE TVCG 15(6), doi:10.1109/TVCG.2009.113"
    public static let source = "colour-science 0.4.6 (BSD-3-Clause), machado2010 dataset"

    /// The tabulated matrix; only severities 0, 0.1, …, 1 exist.
    public static func matrix(_ d: VisionDeficiency, severity: Double) throws(ColorGraphicsError) -> [Double] {
        let step = (severity * 10).rounded()
        guard severity.isFinite, severity >= 0, severity <= 1, abs(severity * 10 - step) < 1e-9 else {
            throw ColorGraphicsError(.invalidValue, at: "/input/modes", "severity \(severity) is not tabulated; the model has 0, 0.1, …, 1 (no interpolation)")
        }
        return tables[d]![Int(step)]
    }

    /// The simulated colour and how far the result left the sRGB cube before clipping.
    public static func simulate(_ v: SRGBValue, _ d: VisionDeficiency, severity: Double) throws(ColorGraphicsError) -> (value: SRGBValue, excursion: Double) {
        let m = try matrix(d, severity: severity)
        func lin(_ u: Double) -> Double { u <= 0.04045 ? u / 12.92 : pow((u + 0.055) / 1.055, 2.4) }
        func enc(_ l: Double) -> Double { l <= 0.0031308 ? 12.92 * l : 1.055 * pow(l, 1 / 2.4) - 0.055 }
        let c = v.components.map(lin)
        var out: [Double] = []
        var excursion = 0.0
        for row in 0..<3 {
            let l = m[3 * row] * c[0] + m[3 * row + 1] * c[1] + m[3 * row + 2] * c[2]
            excursion = max(excursion, -l, l - 1)
            out.append(enc(min(max(l, 0), 1)))
        }
        return (SRGBCodec.value(color: try SRGBCodec.color(components: out), components: out), max(0, excursion))
    }
}

public struct VisionPreviewInput: Hashable, Sendable {
    public var swatches: [String]
    public var modes: [VisionMode]

    public init(swatches: [String], modes: [VisionMode]) {
        self.swatches = swatches
        self.modes = modes
    }
}

public enum VisionLayout: String, Hashable, Sendable, CaseIterable {
    /// One row per mode, swatches as columns.
    case rows
    /// One column per mode, swatches as rows.
    case columns
}

/// One cell: a swatch in one mode; nil value when the swatch has no colour to simulate.
public struct VisionCell: Hashable, Sendable {
    public let swatch: ResolvedSwatch
    public let mode: VisionMode
    public let value: SRGBValue?
    /// Largest linear-light excursion outside [0, 1] before clipping.
    public let excursion: Double
}
