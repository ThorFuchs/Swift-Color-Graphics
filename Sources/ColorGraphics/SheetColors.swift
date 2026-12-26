// SPDX-License-Identifier: Apache-2.0
import Foundation

/// The colours of the sheet around the swatches: page, text, rules, outlines and the marker of unavailable
/// colours. The swatches themselves are data and never take them.
public struct SheetColors: Hashable, Sendable {
    /// The page, and the ring around text over lines. `#RRGGBB`, like every colour here.
    public var background = "#FFFFFF"
    /// Headings, names and ticks.
    public var ink = "#1F2328"
    /// Values, captions and notes.
    public var muted = "#59636E"
    /// Table rules.
    public var rule = "#D0D7DE"
    /// The empty track behind a bar.
    public var track = "#EAEEF2"
    /// Outlines of swatches, drawn thin and translucent.
    public var outline = "#000000"
    /// The ground of the hatch that marks an unavailable colour.
    public var hatchGround = "#F3F4F6"
    /// The lines of that hatch.
    public var hatchLine = "#AEB6BF"
    /// Whether an SVG paints ``background``. The light sheet leaves the page to its host.
    public var paintsBackground = false

    /// The neutral light sheet.
    public static let light = SheetColors()

    /// A sheet in the colours of a document, each `#RRGGBB`. What is nil suits the others; quiet text,
    /// tracks and rules are mixed from them, and text stays at 4.5 to 1 or more against the page.
    public static func styled(background: String? = nil, ink: String? = nil, line: String? = nil,
                              finish: ColorFinish = .refined) -> SheetColors {
        let base = finish == .refined ? SheetColors.refined : .light
        guard background != nil || ink != nil || line != nil else { return base }
        var sheet = base
        if background != nil || ink != nil {
            let white = RGB(hex: "#FFFFFF"), dark = RGB(hex: base.ink)
            let given = ink.map(RGB.init(hex:))
            let paper = background.map(RGB.init(hex:)) ?? (given.map { $0.luminance > 0.4 ? dark : white } ?? white)
            let text = given ?? (dark.contrast(paper) >= white.contrast(paper) ? dark : white)
            sheet.background = paper.hex
            sheet.ink = text.hex
            // The quietest of ten steps that can still be read.
            let steps = stride(from: 0.35, through: 0, by: -0.035).map { text.mixed(paper, $0) }
            sheet.muted = (steps.first { $0.contrast(paper) >= 4.5 } ?? text).hex
            sheet.rule = paper.mixed(text, 0.18).hex
            sheet.track = paper.mixed(text, 0.09).hex
            sheet.outline = text.hex
            sheet.hatchGround = paper.mixed(text, 0.05).hex
            sheet.hatchLine = paper.mixed(text, 0.32).hex
            sheet.paintsBackground = background != nil
        }
        if let line { sheet.rule = RGB(hex: line).hex }
        return sheet
    }

    /// The sheet of the layout that runs in this task.
    @TaskLocal static var current = SheetColors.light

    private struct RGB {
        var r, g, b: Double

        init(_ r: Double, _ g: Double, _ b: Double) { (self.r, self.g, self.b) = (r, g, b) }

        init(hex: String) {
            let v = UInt32(hex.drop { $0 == "#" }.prefix(6), radix: 16) ?? 0
            self.init(Double(v >> 16 & 255) / 255, Double(v >> 8 & 255) / 255, Double(v & 255) / 255)
        }

        var hex: String {
            func byte(_ v: Double) -> Int { Int((min(1, max(0, v)) * 255).rounded()) }
            return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
        }

        var luminance: Double {
            func linear(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
            return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
        }

        func contrast(_ other: RGB) -> Double {
            (max(luminance, other.luminance) + 0.05) / (min(luminance, other.luminance) + 0.05)
        }

        func mixed(_ other: RGB, _ share: Double) -> RGB {
            RGB(r + (other.r - r) * share, g + (other.g - g) * share, b + (other.b - b) * share)
        }
    }
}
