// SPDX-License-Identifier: Apache-2.0
import ColorGraphicsCore

/// How a sheet is finished. The colours and values it shows are the same.
public enum ColorFinish: String, Hashable, Sendable, CaseIterable {
    /// Helvetica, square bars and every technical line.
    case plain
    /// Inter, soft corners, hairlines and more room for the colours. The sheet is only as high as its content,
    /// at most the height of the frame. The default.
    case refined
}

/// What a layout runs with besides its spec.
struct SheetFinish: Sendable {
    var finish = ColorFinish.refined
    var showsNotes = false

    @TaskLocal static var current = SheetFinish()
}

extension SheetColors {
    /// The neutral light sheet of the refined finish.
    public static let refined: SheetColors = {
        var s = SheetColors.light
        s.ink = "#1D1D1F"
        s.muted = "#6E6E73"
        s.rule = "#E3E3E8"
        s.track = "#ECECF0"
        s.hatchGround = "#F7F7F9"
        s.hatchLine = "#D5D5DB"
        return s
    }()

    /// The neutral dark sheet of the refined finish.
    public static let refinedDark: SheetColors = {
        var s = SheetColors.styled(background: "#1C1C1E", ink: "#F5F5F7", line: "#3A3A3C")
        s.muted = "#A1A1A6"
        s.track = "#39393D"
        s.hatchGround = "#242427"
        s.hatchLine = "#4A4A4F"
        return s
    }()
}

/// Deterministic text measurement with the advance widths of Inter, the font of the refined finish.
public enum InterMetrics {
    /// The font profile recorded in the scene receipt of a refined sheet.
    public static let profile = "inter-regular-semibold"
    /// The CSS font stack written into SVG.
    public static let fontFamily = "Inter, system-ui, -apple-system, Helvetica, Arial, sans-serif"

    public static func width(of text: String, size: Double, bold: Bool = false) -> Double {
        let table = bold ? semiboldWidths : regularWidths
        var units = 0
        for scalar in text.unicodeScalars {
            if let w = table[scalar.value] { units += Int(w); continue }
            switch scalar.value {
            case 0x0300...0x036F, 0x200B...0x200D, 0xFE00...0xFE0F: continue
            case 0x3000...0x9FFF, 0xAC00...0xD7AF, 0xFF00...0xFFEF, 0x1F000...0x1FAFF: units += 1000
            default: units += 640
            }
        }
        return Double(units) / 1000 * size
    }
}

extension ColorScene {
    /// Moves the drawing to the top padding and cuts the height to what is drawn, at most the frame's.
    mutating func hugContent(padding: Double) {
        var low = Double.infinity, high = -Double.infinity
        for e in elements { e.extend(&low, &high) }
        guard low < high else { return }
        // Whole steps, so that edges that sit on whole points stay there.
        let dy = (padding - low).rounded()
        if abs(dy) > 0.5 { elements = elements.map { $0.moved(dy) } }
        height = min(height, (high + dy + padding).rounded(.up))
    }
}

extension SceneElement {
    func extend(_ low: inout Double, _ high: inout Double) {
        func add(_ a: Double, _ b: Double) { low = min(low, a); high = max(high, b) }
        switch self {
        case .rect(let r): add(r.y, r.y + r.height)
        case .circle(let c): add(c.cy - c.r, c.cy + c.r)
        case .line(let l): add(min(l.y1, l.y2), max(l.y1, l.y2))
        case .text(let t): add(t.y - t.size * 0.76, t.y + t.size * 0.24)
        case .path(let p):
            for c in p.commands {
                switch c {
                case .move(_, let y), .line(_, let y), .arc(_, _, _, _, let y): add(y, y)
                case .close: break
                }
            }
        case .group(let g): for c in g.children { c.extend(&low, &high) }
        }
    }

    func moved(_ dy: Double) -> SceneElement {
        switch self {
        case .rect(var r): r.y += dy; return .rect(r)
        case .circle(var c): c.cy += dy; return .circle(c)
        case .line(var l): l.y1 += dy; l.y2 += dy; return .line(l)
        case .text(var t): t.y += dy; return .text(t)
        case .path(var p):
            p.commands = p.commands.map { c in
                switch c {
                case .move(let x, let y): .move(x, y + dy)
                case .line(let x, let y): .line(x, y + dy)
                case .arc(let r, let large, let sweep, let x, let y): .arc(r: r, large: large, sweep: sweep, x: x, y: y + dy)
                case .close: .close
                }
            }
            return .path(p)
        case .group(var g): g.children = g.children.map { $0.moved(dy) }; return .group(g)
        }
    }
}
