// SPDX-License-Identifier: Apache-2.0
#if canImport(CoreGraphics) && canImport(CoreText)
import ColorGraphics
import CoreGraphics
import CoreText
import Foundation

/// Draws a ``ColorScene`` into a one-page vector PDF with CoreGraphics and
/// CoreText, matching the SVG: the same geometry, sRGB colours, the 45°
/// hatch for unavailable colours, linear gradients with the scene's stops,
/// and text without kerning in the face the layout measured: Helvetica, or Inter for the refined finish.
/// Where Inter is not registered, the system font takes its place, set to the measured width.
/// Text stays text. Apple platforms only.
public struct PDFRenderer: Sendable {
    public enum Failure: Error, Sendable {
        /// CoreGraphics did not create a PDF context.
        case context
    }

    public init() {}

    /// The scene as one PDF page of the scene's size, in points.
    public func render(_ scene: ColorScene) throws -> Data {
        let data = NSMutableData()
        var box = CGRect(x: 0, y: 0, width: scene.width, height: scene.height)
        let info = [kCGPDFContextTitle: scene.title as CFString] as CFDictionary
        guard let consumer = CGDataConsumer(data: data as CFMutableData),
              let context = CGContext(consumer: consumer, mediaBox: &box, info) else { throw Failure.context }
        context.beginPDFPage(nil)
        draw(scene, in: context)
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }

    /// Draws the scene with its top-left corner at the context's origin, y pointing down.
    public func draw(_ scene: ColorScene, in context: CGContext) {
        context.saveGState()
        context.translateBy(x: 0, y: scene.height)
        context.scaleBy(x: 1, y: -1)
        context.setFillColor(color(scene.sheet.background))
        context.fill(CGRect(x: 0, y: 0, width: scene.width, height: scene.height))
        draw(scene.elements, sheet: scene.sheet, isInter: scene.receipt.fontProfile == InterMetrics.profile, in: context)
        context.restoreGState()
    }

    func draw(_ elements: [SceneElement], sheet: SheetColors, isInter: Bool = false, in context: CGContext) {
        for element in elements {
            switch element {
            case .rect(let r):
                let rect = CGRect(x: r.x, y: r.y, width: r.width, height: r.height)
                let radius = max(0, min(r.cornerRadius, r.width / 2, r.height / 2))
                paint(CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil), bounds: rect,
                      fill: r.fill, stroke: r.stroke, sheet: sheet, in: context)
            case .circle(let c):
                let rect = CGRect(x: c.cx - c.r, y: c.cy - c.r, width: 2 * c.r, height: 2 * c.r)
                paint(CGPath(ellipseIn: rect, transform: nil), bounds: rect, fill: c.fill, stroke: c.stroke, sheet: sheet, in: context)
            case .path(let p):
                let path = cgPath(p.commands)
                paint(path, bounds: path.boundingBoxOfPath, fill: p.fill, stroke: p.stroke, sheet: sheet, in: context)
            case .line(let l):
                let path = CGMutablePath()
                path.move(to: CGPoint(x: l.x1, y: l.y1))
                path.addLine(to: CGPoint(x: l.x2, y: l.y2))
                paint(path, bounds: path.boundingBoxOfPath, fill: .none, stroke: l.stroke, sheet: sheet, in: context)
            case .text(let t):
                drawText(t, sheet: sheet, isInter: isInter, in: context)
            case .group(let g):
                draw(g.children, sheet: sheet, isInter: isInter, in: context)
            }
        }
    }

    func paint(_ path: CGPath, bounds: CGRect, fill: SceneFill, stroke: SceneStroke?, sheet: SheetColors, in context: CGContext) {
        switch fill {
        case .none:
            break
        case .color(let hex):
            context.addPath(path)
            context.setFillColor(color(hex))
            context.fillPath()
        case .unavailable:
            context.saveGState()
            context.addPath(path)
            context.clip()
            context.setFillColor(color(sheet.hatchGround))
            context.fill(bounds)
            context.setStrokeColor(color(sheet.hatchLine))
            context.setLineWidth(3)
            // The SVG pattern: lines 8 apart, rotated 45° (x + y = constant).
            let step = 8 * 2.0.squareRoot()
            var c = ((bounds.minX + bounds.minY) / step).rounded(.down) * step
            while c <= bounds.maxX + bounds.maxY {
                context.move(to: CGPoint(x: c - bounds.minY + 0, y: bounds.minY))
                context.addLine(to: CGPoint(x: c - bounds.maxY, y: bounds.maxY))
                c += step
            }
            context.strokePath()
            context.restoreGState()
        case .gradient(let g):
            let space = CGColorSpace(name: CGColorSpace.sRGB)!
            let colors = g.stops.map { color($0.color) } as CFArray
            let locations = g.stops.map { CGFloat($0.offset) }
            guard let gradient = CGGradient(colorsSpace: space, colors: colors, locations: locations) else { break }
            context.saveGState()
            context.addPath(path)
            context.clip()
            let end = g.vertical ? CGPoint(x: bounds.minX, y: bounds.maxY) : CGPoint(x: bounds.maxX, y: bounds.minY)
            context.drawLinearGradient(gradient, start: CGPoint(x: bounds.minX, y: bounds.minY), end: end, options: [])
            context.restoreGState()
        }
        if let stroke {
            context.saveGState()
            context.addPath(path)
            context.setStrokeColor(color(stroke.color, alpha: stroke.opacity))
            context.setLineWidth(stroke.width)
            context.setLineDash(phase: 0, lengths: stroke.dash.map { CGFloat($0) })
            context.strokePath()
            context.restoreGState()
        }
    }

    /// SVG path commands; arcs are circular endpoint arcs (SVG F.6.5 with rx = ry).
    func cgPath(_ commands: [PathCommand]) -> CGPath {
        let p = CGMutablePath()
        var current = CGPoint.zero
        for command in commands {
            switch command {
            case .move(let x, let y):
                current = CGPoint(x: x, y: y)
                p.move(to: current)
            case .line(let x, let y):
                current = CGPoint(x: x, y: y)
                p.addLine(to: current)
            case .arc(let r, let large, let sweep, let x, let y):
                let end = CGPoint(x: x, y: y)
                let hx = (current.x - end.x) / 2, hy = (current.y - end.y) / 2
                let d2 = hx * hx + hy * hy
                guard d2 > 0 else { continue }
                let radius = max(CGFloat(r), d2.squareRoot())
                let k = ((radius * radius - d2) / d2).squareRoot() * (large != sweep ? 1 : -1)
                let center = CGPoint(x: k * hy + (current.x + end.x) / 2, y: -k * hx + (current.y + end.y) / 2)
                let a0 = atan2(current.y - center.y, current.x - center.x)
                let a1 = atan2(end.y - center.y, end.x - center.x)
                // y points down: SVG sweep 1 runs towards increasing angles.
                p.addArc(center: center, radius: radius, startAngle: a0, endAngle: a1, clockwise: !sweep)
                current = end
            case .close:
                p.closeSubpath()
            }
        }
        return p
    }

    func drawText(_ t: SceneText, sheet: SheetColors, isInter: Bool, in context: CGContext) {
        let measured = isInter ? InterMetrics.width(of: t.text, size: t.size, bold: t.bold) : nil
        var font = CTFontCreateWithName((isInter ? t.bold ? "Inter-SemiBold" : "Inter-Regular" : t.bold ? "Helvetica-Bold" : "Helvetica") as CFString, t.size, nil)
        var stretch = 1.0
        if isInter, !(CTFontCopyFamilyName(font) as String).hasPrefix("Inter") {
            font = CTFontCreateUIFontForLanguage(t.bold ? .emphasizedSystem : .system, t.size, nil) ?? font
            stretch = 0
        }
        let attributes: [CFString: Any] = [
            kCTFontAttributeName: font,
            kCTForegroundColorFromContextAttributeName: true as CFBoolean,
            kCTKernAttributeName: 0 as CFNumber,
            kCTLigatureAttributeName: 0 as CFNumber,
        ]
        guard let string = CFAttributedStringCreate(nil, t.text as CFString, attributes as CFDictionary) else { return }
        let line = CTLineCreateWithAttributedString(string)
        let natural = CTLineGetTypographicBounds(line, nil, nil, nil)
        if stretch == 0 { stretch = natural > 0 ? min(1.1, max(0.9, (measured ?? natural) / natural)) : 1 }
        let width = natural * stretch
        let x = t.anchor == .start ? t.x : t.anchor == .middle ? t.x - width / 2 : t.x - width
        context.saveGState()
        context.textMatrix = .identity
        context.translateBy(x: x, y: t.y)
        context.scaleBy(x: stretch, y: -1)
        if t.halo {
            context.setTextDrawingMode(.stroke)
            context.setLineWidth(3)
            context.setLineJoin(.round)
            context.setStrokeColor(color(sheet.background))
            context.textPosition = .zero
            CTLineDraw(line, context)
        }
        context.setTextDrawingMode(.fill)
        context.setFillColor(color(t.color))
        context.textPosition = .zero
        CTLineDraw(line, context)
        context.restoreGState()
    }

    func color(_ hex: String, alpha: Double = 1) -> CGColor {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        let v = UInt32(digits, radix: 16) ?? 0
        return CGColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                       blue: CGFloat(v & 0xFF) / 255, alpha: CGFloat(alpha))
    }
}
#endif
