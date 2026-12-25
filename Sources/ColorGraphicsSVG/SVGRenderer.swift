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
        let isInter = scene.receipt.fontProfile == InterMetrics.profile
        out += " font-family=\"\(isInter ? InterMetrics.fontFamily : HelveticaMetrics.fontFamily)\""
        out += " data-engine=\"\(escape(scene.receipt.engineVersion))\" data-profile=\"\(escape(scene.receipt.profile))\""
        out += " data-color-reference=\"\(escape(scene.receipt.colorReference))\" data-output-profile=\"\(escape(scene.receipt.outputProfile))\""
        out += " data-font-profile=\"\(escape(scene.receipt.fontProfile))\" data-unit=\"\(scene.receipt.unit.rawValue)\">\n"
        out += "<title id=\"\(idPrefix)title\">\(escape(scene.title))</title>\n"
        out += "<desc id=\"\(idPrefix)desc\">\(escape(scene.summary))</desc>\n"
        var gradients: [SceneGradient] = []
        collectGradients(scene.elements, into: &gradients)
        let hatch = contains(scene.elements, where: { e in
            switch e {
            case .rect(let r): r.fill == .unavailable
            case .path(let p): p.fill == .unavailable
            case .circle(let c): c.fill == .unavailable
            default: false
            }
        })
        if hatch || !gradients.isEmpty { out += "<defs>\n" }
        for (i, g) in gradients.enumerated() {
            out += "<linearGradient id=\"\(idPrefix)gradient-\(i + 1)\" x1=\"0\" y1=\"0\" x2=\"\(g.vertical ? 0 : 1)\" y2=\"\(g.vertical ? 1 : 0)\">"
            for stop in g.stops { out += "<stop offset=\"\(num(stop.offset, digits: 6))\" stop-color=\"\(stop.color)\"/>" }
            out += "</linearGradient>\n"
        }
        if hatch {
            out += "<pattern id=\"\(idPrefix)unavailable\" width=\"8\" height=\"8\" patternUnits=\"userSpaceOnUse\" patternTransform=\"rotate(45)\">"
            out += "<rect width=\"8\" height=\"8\" fill=\"\(scene.sheet.hatchGround)\"/><line x1=\"0\" y1=\"0\" x2=\"0\" y2=\"8\" stroke=\"\(scene.sheet.hatchLine)\" stroke-width=\"3\"/>"
            out += "</pattern>\n"
        }
        if hatch || !gradients.isEmpty { out += "</defs>\n" }
        if scene.sheet.paintsBackground { out += "<rect width=\"\(w)\" height=\"\(h)\" fill=\"\(scene.sheet.background)\"/>\n" }
        for e in scene.elements { write(e, indent: "", gradients: gradients, haloColor: scene.sheet.background, boldWeight: isInter ? "600" : "bold", into: &out) }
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

    private func collectGradients(_ elements: [SceneElement], into list: inout [SceneGradient]) {
        for e in elements {
            switch e {
            case .rect(let r): if case .gradient(let g) = r.fill, !list.contains(g) { list.append(g) }
            case .path(let p): if case .gradient(let g) = p.fill, !list.contains(g) { list.append(g) }
            case .group(let g): collectGradients(g.children, into: &list)
            default: break
            }
        }
    }

    private func fill(_ f: SceneFill, gradients: [SceneGradient]) -> String {
        switch f {
        case .none: " fill=\"none\""
        case .color(let hex): " fill=\"\(hex)\""
        case .unavailable: " fill=\"url(#\(idPrefix)unavailable)\" data-unavailable=\"true\""
        case .gradient(let g): " fill=\"url(#\(idPrefix)gradient-\(gradients.firstIndex(of: g)! + 1))\""
        }
    }

    private func write(_ e: SceneElement, indent: String, gradients: [SceneGradient], haloColor: String, boldWeight: String, into out: inout String) {
        switch e {
        case .rect(let r):
            out += indent + "<rect x=\"\(num(r.x))\" y=\"\(num(r.y))\" width=\"\(num(r.width))\" height=\"\(num(r.height))\""
            if r.cornerRadius > 0 { out += " rx=\"\(num(r.cornerRadius))\"" }
            out += fill(r.fill, gradients: gradients)
            if let s = r.stroke { out += stroke(s) }
            out += "/>\n"
        case .path(let p):
            let d = p.commands.map { c -> String in
                switch c {
                case .move(let x, let y): "M\(num(x)) \(num(y))"
                case .line(let x, let y): "L\(num(x)) \(num(y))"
                case .arc(let r, let large, let sweep, let x, let y): "A\(num(r)) \(num(r)) 0 \(large ? 1 : 0) \(sweep ? 1 : 0) \(num(x)) \(num(y))"
                case .close: "Z"
                }
            }.joined(separator: " ")
            out += indent + "<path d=\"\(d)\"" + fill(p.fill, gradients: gradients)
            if let s = p.stroke { out += stroke(s) }
            out += "/>\n"
        case .circle(let c):
            out += indent + "<circle cx=\"\(num(c.cx))\" cy=\"\(num(c.cy))\" r=\"\(num(c.r))\"" + fill(c.fill, gradients: gradients)
            if let s = c.stroke { out += stroke(s) }
            out += "/>\n"
        case .text(let t):
            out += indent + "<text x=\"\(num(t.x))\" y=\"\(num(t.y))\" font-size=\"\(num(t.size))\""
            if t.bold { out += " font-weight=\"\(boldWeight)\"" }
            if t.anchor != .start { out += " text-anchor=\"\(t.anchor.rawValue)\"" }
            if t.halo { out += " stroke=\"\(haloColor)\" stroke-width=\"3\" stroke-linejoin=\"round\" paint-order=\"stroke\"" }
            out += " fill=\"\(t.color)\">\(escape(t.text))</text>\n"
        case .line(let l):
            out += indent + "<line x1=\"\(num(l.x1))\" y1=\"\(num(l.y1))\" x2=\"\(num(l.x2))\" y2=\"\(num(l.y2))\"\(stroke(l.stroke))/>\n"
        case .group(let g):
            out += indent + "<g id=\"\(idPrefix)\(g.id)\""
            for m in g.metadata { out += " data-\(m.key)=\"\(escape(m.value))\"" }
            out += ">\n"
            if let title = g.title { out += indent + "  <title>\(escape(title))</title>\n" }
            for c in g.children { write(c, indent: indent + "  ", gradients: gradients, haloColor: haloColor, boldWeight: boldWeight, into: &out) }
            out += indent + "</g>\n"
        }
    }

    private func stroke(_ s: SceneStroke) -> String {
        var a = " stroke=\"\(s.color)\" stroke-width=\"\(num(s.width))\""
        if s.opacity < 1 { a += " stroke-opacity=\"\(num(s.opacity))\"" }
        if !s.dash.isEmpty { a += " stroke-dasharray=\"\(s.dash.map { num($0) }.joined(separator: " "))\"" }
        return a
    }

    /// Two decimals at most, no trailing zeros, no exponent.
    private func num(_ v: Double, digits: Int = 2) -> String {
        var unit = 1
        for _ in 0..<digits { unit *= 10 }
        let scaled = Int((abs(v) * Double(unit)).rounded())
        let whole = scaled / unit, frac = scaled % unit
        var s = (v < 0 && scaled != 0 ? "-" : "") + String(whole)
        if frac != 0 {
            var f = String(frac)
            while f.count < digits { f = "0" + f }
            while f.hasSuffix("0") { f.removeLast() }
            s += "." + f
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
