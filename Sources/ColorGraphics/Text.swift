// SPDX-License-Identifier: Apache-2.0

/// Deterministic text measurement with Helvetica's AFM advance widths.
///
/// No platform font system is asked, so layout is identical on every
/// platform. Characters outside the AFM tables get a fixed fallback width.
public enum HelveticaMetrics {
    /// The font profile recorded in every scene receipt.
    public static let profile = "helvetica-afm-core14"
    /// The CSS font stack written into SVG.
    public static let fontFamily = "Helvetica, Arial, sans-serif"

    public static func width(of text: String, size: Double, bold: Bool = false) -> Double {
        let table = bold ? boldWidths : regularWidths
        var units = 0
        for scalar in text.unicodeScalars {
            if let w = table[scalar.value] { units += Int(w); continue }
            switch scalar.value {
            case 0x0300...0x036F, 0x200B...0x200D, 0xFE00...0xFE0F: continue
            case 0x2190...0x21FF: units += 584
            case 0x3000...0x9FFF, 0xAC00...0xD7AF, 0xFF00...0xFFEF, 0x1F000...0x1FAFF: units += 1000
            default: units += bold ? 611 : 556
            }
        }
        return Double(units) / 1000 * size
    }

    /// The text, shortened with an ellipsis to fit `maximumWidth`.
    public static func fit(_ text: String, maximumWidth: Double, size: Double, bold: Bool = false) -> (text: String, truncated: Bool) {
        shortened(text, to: maximumWidth) { width(of: $0, size: size, bold: bold) }
    }

    static func shortened(_ text: String, to maximumWidth: Double, by width: (String) -> Double) -> (text: String, truncated: Bool) {
        guard width(text) > maximumWidth else { return (text, false) }
        var characters = Array(text)
        while !characters.isEmpty {
            characters.removeLast()
            let candidate = String(characters).trimmingTrailingSpaces + "…"
            if width(candidate) <= maximumWidth { return (candidate, true) }
        }
        return ("", true)
    }
}

extension String {
    var trimmingTrailingSpaces: String {
        var s = Substring(self)
        while s.last == " " { s = s.dropLast() }
        return String(s)
    }
}
