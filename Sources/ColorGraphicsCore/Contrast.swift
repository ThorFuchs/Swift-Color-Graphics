// SPDX-License-Identifier: Apache-2.0
import Foundation

// CG03C: contrast pair matrix (Design/Derived-Inputs-R1.md §4).

/// The WCAG 2.2 contrast ratio of opaque sRGB colours, as named metric
/// `wcag22-relative-luminance-contrast`, version `candidate-1`.
///
/// Relative luminance L = 0.2126 R + 0.7152 G + 0.0722 B of linear-light
/// sRGB, with the sRGB decode threshold 0.04045 (IEC 61966-2-1, as WCAG 2.2
/// notes); ratio (L1 + 0.05) / (L2 + 0.05) with L1 the lighter. Only opaque
/// colours: no compositing, no alpha.
public enum ContrastMetric {
    public static let id = "wcag22-relative-luminance-contrast"
    public static let version = "candidate-1"

    public static func relativeLuminance(_ v: SRGBValue) -> Double {
        func lin(_ u: Double) -> Double { u <= 0.04045 ? u / 12.92 : pow((u + 0.055) / 1.055, 2.4) }
        let c = v.components
        return 0.2126 * lin(c[0]) + 0.7152 * lin(c[1]) + 0.0722 * lin(c[2])
    }

    /// Symmetric; between 1 and 21.
    public static func ratio(_ a: SRGBValue, _ b: SRGBValue) -> Double {
        let la = relativeLuminance(a), lb = relativeLuminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// The ratio for display, truncated (never rounded up) to two decimals,
    /// so a shown value never suggests a pass the exact value misses.
    public static func displayText(_ ratio: Double) -> String {
        let hundredths = Int((ratio * 100 + 1e-9).rounded(.down))
        let frac = hundredths % 100
        return "\(hundredths / 100).\(frac < 10 ? "0" : "")\(frac):1"
    }
}

/// A WCAG 2.2 text contrast criterion, scoped to one level and text size class.
public struct ContrastCriterion: Hashable, Sendable {
    public enum Level: String, Hashable, Sendable, CaseIterable { case AA, AAA }
    public enum TextSize: String, Hashable, Sendable, CaseIterable { case normal, large }

    public var level: Level
    public var textSize: TextSize

    public init(level: Level, textSize: TextSize) {
        self.level = level
        self.textSize = textSize
    }

    /// SC 1.4.3 (AA): 4.5, large text 3. SC 1.4.6 (AAA): 7, large text 4.5.
    public var threshold: Double {
        switch (level, textSize) {
        case (.AA, .normal): 4.5
        case (.AA, .large): 3
        case (.AAA, .normal): 7
        case (.AAA, .large): 4.5
        }
    }

    public var successCriterion: String { level == .AA ? "1.4.3 Contrast (Minimum)" : "1.4.6 Contrast (Enhanced)" }

    public var summary: String { "WCAG 2.2 \(level.rawValue), \(textSize.rawValue) text, ≥ \(formatNumber(threshold)):1 (SC \(successCriterion))" }

    /// Compares the exact ratio, never a rounded one.
    public func isMet(by ratio: Double) -> Bool { ratio >= threshold }
}

public struct ContrastMatrixInput: Hashable, Sendable {
    public var foregrounds: [String]
    public var backgrounds: [String]
    /// nil: show ratios without a criterion.
    public var criterion: ContrastCriterion?

    public init(foregrounds: [String], backgrounds: [String], criterion: ContrastCriterion?) {
        self.foregrounds = foregrounds
        self.backgrounds = backgrounds
        self.criterion = criterion
    }
}

public enum ContrastLayout: String, Hashable, Sendable, CaseIterable {
    case pairCards, matrix
}

/// One foreground on one background.
public struct ContrastPair: Hashable, Sendable {
    public let foreground: ResolvedSwatch
    public let background: ResolvedSwatch
    /// nil when either side has no colour: no ratio and no verdict.
    public let ratio: Double?
    /// nil without a criterion or without a ratio.
    public let meetsCriterion: Bool?
}

/// Which palette extraction an image palette shows.
public struct ImagePaletteInput: Hashable, Sendable {
    public var imageID: String
    public var extraction: PaletteExtraction

    public init(imageID: String, extraction: PaletteExtraction) {
        self.imageID = imageID
        self.extraction = extraction
    }
}

public enum ImagePaletteLayout: String, Hashable, Sendable, CaseIterable {
    case imageAbove, imageBeside
}

public enum AspectPolicy: String, Hashable, Sendable, CaseIterable {
    /// The whole image, the analysed region outlined.
    case fit
    /// Only the analysed region.
    case analyzedCrop
}
