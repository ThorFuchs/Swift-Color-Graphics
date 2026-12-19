// SPDX-License-Identifier: Apache-2.0
import ColorGraphics
import ColorGraphicsCore

/// Writes a ``ColorScene`` as a standalone SVG document.
///
/// Output is deterministic: equal scenes give byte-equal SVG. The document
/// has no scripts, no external references and no CSS; colours are written as
/// sRGB hex, the unavailable marker is a hatch pattern, and every swatch or
/// role group carries its title and `data-` metadata as text.
public struct SVGRenderer: Sendable {
    /// Prefix for every ID, so several graphics can share one HTML page.
    public var idPrefix: String

    /// - Throws: ``ColorDiagnostic/Code/invalidValue`` unless the prefix is
    ///   empty or ASCII letters, digits, `-` and `_` starting with a letter.
    public init(idPrefix: String = "cg-") throws(ColorGraphicsError) {
        let ok = idPrefix.isEmpty || (idPrefix.unicodeScalars.first!.properties.isAlphabetic && idPrefix.unicodeScalars.allSatisfy {
            ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0) || $0 == "-" || $0 == "_"
        })
        guard ok else { throw ColorGraphicsError(.invalidValue, at: "/idPrefix", "invalid SVG ID prefix \"\(idPrefix)\"") }
        self.idPrefix = idPrefix
    }

    public func render(_ scene: ColorScene) -> String {
        var out = ""
        let w = num(scene.width), h = num(scene.height)
        out += "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"\(w)\" height=\"\(h)\" viewBox=\"0 0 \(w) \(h)\""
        out += " role=\"img\" aria-labelledby=\"\(idPrefix)title \(idPrefix)desc\""
        out += " font-family=\"\(HelveticaMetrics.fontFamily)\""
        out += " data-engine=\"\(escape(scene.receipt.engineVersion))\" data-profile=\"\(escape(scene.receipt.profile))\""
        out += " data-color-reference=\"\(escape(scene.receipt.colorReference))\" data-output-profile=\"\(escape(scene.receipt.outputProfile))\""
        out += " data-font-profile=\"\(escape(scene.receipt.fontProfile))\" data-unit=\"\(scene.receipt.unit.rawValue)\">\n"
        out += "<title id=\"\(idPrefix)title\">\(escape(scene.title))</title>\n"
        out += "<desc id=\"\(idPrefix)desc\">\(escape(scene.summary))</desc>\n"
        if contains(scene.elements, where: { if case .rect(let r) = $0, r.fill == .unavailable { true } else { false } }) {
            out += "<defs><pattern id=\"\(idPrefix)unavailable\" width=\"8\" height=\"8\" patternUnits=\"userSpaceOnUse\" patternTransform=\"rotate(45)\">"
            out += "<rect width=\"8\" height=\"8\" fill=\"#F3F4F6\"/><line x1=\"0\" y1=\"0\" x2=\"0\" y2=\"8\" stroke=\"#AEB6BF\" stroke-width=\"3\"/>"
            out += "</pattern></defs>\n"
        }
        for e in scene.elements { write(e, indent: "", into: &out) }
        out += "</svg>\n"
        return out
    }

    private func contains(_ elements: [SceneElement], where test: (SceneElement) -> Bool) -> Bool {
        elements.contains { e in
            if test(e) { return true }
            if case .group(let g) = e { return contains(g.children, where: test) }
            return false
        }
    }

    private func write(_ e: SceneElement, indent: String, into out: inout String) {
        switch e {
        case .rect(let r):
            out += indent + "<rect x=\"\(num(r.x))\" y=\"\(num(r.y))\" width=\"\(num(r.width))\" height=\"\(num(r.height))\""
            if r.cornerRadius > 0 { out += " rx=\"\(num(r.cornerRadius))\"" }
            switch r.fill {
            case .none: out += " fill=\"none\""
            case .color(let hex): out += " fill=\"\(hex)\""
            case .unavailable: out += " fill=\"url(#\(idPrefix)unavailable)\" data-unavailable=\"true\""
            }
            if let s = r.stroke { out += stroke(s) }
            out += "/>\n"
        case .text(let t):
            out += indent + "<text x=\"\(num(t.x))\" y=\"\(num(t.y))\" font-size=\"\(num(t.size))\""
            if t.bold { out += " font-weight=\"bold\"" }
            if t.anchor != .start { out += " text-anchor=\"\(t.anchor.rawValue)\"" }
            out += " fill=\"\(t.color)\">\(escape(t.text))</text>\n"
        case .line(let l):
            out += indent + "<line x1=\"\(num(l.x1))\" y1=\"\(num(l.y1))\" x2=\"\(num(l.x2))\" y2=\"\(num(l.y2))\"\(stroke(l.stroke))/>\n"
        case .group(let g):
            out += indent + "<g id=\"\(idPrefix)\(g.id)\""
            for m in g.metadata { out += " data-\(m.key)=\"\(escape(m.value))\"" }
            out += ">\n"
            if let title = g.title { out += indent + "  <title>\(escape(title))</title>\n" }
            for c in g.children { write(c, indent: indent + "  ", into: &out) }
            out += indent + "</g>\n"
        }
    }

    private func stroke(_ s: SceneStroke) -> String {
        var a = " stroke=\"\(s.color)\" stroke-width=\"\(num(s.width))\""
        if s.opacity < 1 { a += " stroke-opacity=\"\(num(s.opacity))\"" }
        if !s.dash.isEmpty { a += " stroke-dasharray=\"\(s.dash.map(num).joined(separator: " "))\"" }
        return a
    }

    /// Two decimals at most, no trailing zeros, no exponent.
    private func num(_ v: Double) -> String {
        let r = (v * 100).rounded() / 100
        let scaled = Int((abs(r) * 100).rounded())
        let whole = scaled / 100, frac = scaled % 100
        var s = (r < 0 && scaled != 0 ? "-" : "") + String(whole)
        if frac != 0 {
            s += "." + (frac < 10 ? "0" : "") + String(frac)
            while s.hasSuffix("0") { s.removeLast() }
        }
        return s
    }

    private func escape(_ s: String) -> String {
        var out = ""
        for c in s.unicodeScalars {
            switch c {
            case "&": out += "&amp;"
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "\"": out += "&quot;"
            case "\n": out += "&#10;"
            default:
                // XML 1.0 forbids most control characters.
                if c.value < 0x20 && c != "\t" { continue }
                out.unicodeScalars.append(c)
            }
        }
        return out
    }
}
