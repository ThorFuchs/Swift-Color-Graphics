// SPDX-License-Identifier: Apache-2.0
import ColorGraphicsCore
import Foundation

// CG02B and CG03 layouts: proportion strip, gradient bar and samples,
// direct grid, tone scale, hue wheel and hue spectrum.

extension Layout {
    /// Point at `radius` and `angle` (degrees, 0 at the top, clockwise).
    static func polar(_ cx: Double, _ cy: Double, _ radius: Double, _ angle: Double) -> (x: Double, y: Double) {
        let a = angle * .pi / 180
        return (cx + radius * sin(a), cy - radius * cos(a))
    }

    /// An annular sector between radii r0 < r1 from angle a0 to a1 (a1 > a0, at most 360°).
    static func sector(_ cx: Double, _ cy: Double, _ r0: Double, _ r1: Double, _ a0: Double, _ a1: Double) -> [PathCommand] {
        let large = a1 - a0 > 180
        let o0 = polar(cx, cy, r1, a0), o1 = polar(cx, cy, r1, a1)
        let i1 = polar(cx, cy, r0, a1), i0 = polar(cx, cy, r0, a0)
        return [.move(o0.x, o0.y), .arc(r: r1, large: large, sweep: true, x: o1.x, y: o1.y), .line(i1.x, i1.y),
                .arc(r: r0, large: large, sweep: false, x: i0.x, y: i0.y), .close]
    }

    func caption(_ s: String, y: Double, size: Double = 11) -> LabelLine { LabelLine(text: s, bold: false, size: size, color: Style.muted) }

    func hueText(_ hue: Double) -> String { formatNumber(HSLCoordinates.normalized(hue), digits: 1) + "°" }

    mutating func captionBlock(_ lines: [LabelLine], top y: Double) -> Double {
        var out: [SceneElement] = []
        let h = labelBlock(lines, x: left, top: y, maxWidth: width, into: &out)
        elements += out
        return h
    }

    /// Small print about methods and limits. A sheet without notes keeps it in the summary; returns the height drawn.
    mutating func noteBlock(_ lines: [LabelLine], top y: Double, gap: Double = 0) -> Double {
        guard Style.showsNotes else {
            summary.append(lines.map(\.text).joined(separator: " "))
            return 0
        }
        return captionBlock(lines, top: y) + gap
    }

    /// The height of one line of small print with its distance, 0 on a sheet without notes.
    var noteHeight: Double { Style.showsNotes ? Style.lineHeight(11) + (Style.refined ? 12 : 6) : 0 }

    /// A place along a path: `t = 0.25`, or `25 %` on a refined sheet.
    func placeText(_ t: Double, plain: String = "t = ") -> String {
        Style.refined ? formatNumber(t * 100, digits: 1) + " %" : plain + formatNumber(t)
    }

    /// A chip with a label block, horizontal (labels below) or vertical (labels beside).
    mutating func strip(_ items: [(swatch: ResolvedSwatch?, lines: [LabelLine], id: String, title: String, meta: [SceneGroup.Metadata])],
                        orientation: Orientation, top y0: Double, height h: Double, missingText: String = "MISSING") throws(ColorGraphicsError) {
        let gap = Style.gap
        let n = Double(items.count)
        let colW = (width - gap * (n - 1)) / n
        let texts = compact(items.map(\.lines), width: orientation == .horizontal ? colW : width * 0.5)
        let labelH = texts.map(Self.blockHeight).max() ?? 0
        switch orientation {
        case .horizontal:
            let chipH = Style.highest(min(h - labelH - 8, 220), width: colW)
            guard colW >= 40, chipH >= 24 else { throw overflow("a strip of \(items.count) entries") }
            for (i, item) in items.enumerated() {
                let x = left + Double(i) * (colW + gap)
                var children: [SceneElement] = []
                chip(item.swatch, x: x, y: y0, width: colW, height: chipH, missingText: missingText, into: &children)
                _ = labelBlock(texts[i], x: x, top: y0 + chipH + 8, maxWidth: colW, into: &children)
                summary.append(item.title)
                group(item.id, title: item.title, metadata: item.meta, children: children)
            }
        case .vertical:
            let rowH = Style.refined ? min((h - gap * (n - 1)) / n, 72) : (h - gap * (n - 1)) / n
            let chipW = min(width * 0.45, 260)
            guard rowH >= max(24, labelH) else { throw overflow("a vertical strip of \(items.count) entries") }
            for (i, item) in items.enumerated() {
                let y = y0 + Double(i) * (rowH + gap)
                var children: [SceneElement] = []
                chip(item.swatch, x: left, y: y, width: chipW, height: rowH, missingText: missingText, into: &children)
                _ = labelBlock(texts[i], x: left + chipW + 16, top: y + (rowH - Self.blockHeight(texts[i])) / 2,
                               maxWidth: width - chipW - 16, into: &children)
                summary.append(item.title)
                group(item.id, title: item.title, metadata: item.meta, children: children)
            }
        }
    }

    func lines(_ values: [String]) -> [LabelLine] {
        values.enumerated().map { i, v in
            LabelLine(text: v, bold: i == 0, size: i == 0 ? Style.primarySize : Style.secondarySize, color: i == 0 ? Style.ink : Style.muted)
        }
    }

    // MARK: Proportion strip (CG02B)

    mutating func proportion(basis: ProportionBasis, denominator: Double, shares: [ResolvedShare], residual: Double,
                             orientation: Orientation, labels: [LabelField]) throws(ColorGraphicsError) {
        let basisLines: [LabelLine]
        switch basis {
        case .authorTarget(let label):
            basisLines = [LabelLine(text: label, bold: true, size: Style.headingSize, color: Style.ink),
                          caption("Author target allocation of \(formatNumber(denominator)) · not a measurement", y: 0)]
        case .imagePopulation(let i):
            basisLines = [LabelLine(text: "Measured image population: \(i.imageID)", bold: true, size: Style.headingSize, color: Style.ink),
                          caption("\(i.algorithm) \(i.algorithmVersion) · region \(i.region) · alpha ≥ \(i.minimumAlpha) · \(i.sampling) · \(i.workingSpace)", y: 0),
                          caption("Denominator: \(formatNumber(denominator)) eligible samples", y: 0)]
        }
        let title = Style.refined && basis.isMeasured ? [LabelLine(text: basis.label, bold: true, size: Style.headingSize, color: Style.ink)] : [basisLines[0]]
        var y = top + captionBlock(title, top: top)
        y += noteBlock(Array(basisLines.dropFirst()), top: y) + (Style.refined ? 10 : 14)

        struct Segment { var swatch: ResolvedSwatch?; var weight: Double; var lines: [LabelLine]; var id: String; var title: String; var meta: [SceneGroup.Metadata] }
        func shareText(_ w: Double) -> String { formatNumber(w / denominator * 100, digits: 1) + " %" }
        func countText(_ w: Double) -> String { "\(formatNumber(w)) of \(formatNumber(denominator))" }
        var segments: [Segment] = shares.enumerated().map { i, s in
            let values = labels.map { f -> String in
                switch f {
                case .share: shareText(s.weight)
                case .count: countText(s.weight)
                default: s.swatch.text(f)
                }
            }
            return Segment(swatch: s.swatch, weight: s.weight, lines: lines(values), id: "share-\(i + 1)-\(s.swatch.swatch.id)",
                           title: "\(s.swatch.text(.name)) \(shareText(s.weight)) (\(countText(s.weight)))",
                           meta: [.init("position", String(i + 1)), .init("weight", formatNumber(s.weight, digits: 9)),
                                  .init("denominator", formatNumber(denominator, digits: 9))] + metadata(s.swatch))
        }
        if residual > 0 {
            let values = labels.map { f -> String in
                switch f {
                case .share: shareText(residual)
                case .count: countText(residual)
                case .name: "Unassigned"
                default: ""
                }
            }.filter { !$0.isEmpty }
            segments.append(Segment(swatch: nil, weight: residual, lines: lines(values), id: "residual",
                                    title: "Unassigned \(shareText(residual)) (\(countText(residual)))",
                                    meta: [.init("residual", formatNumber(residual, digits: 9)), .init("denominator", formatNumber(denominator, digits: 9))]))
        }

        let legendH = segments.map { Self.blockHeight($0.lines) }.max() ?? 0
        if Style.refined, orientation == .horizontal {
            try refinedShares(segments.map { ($0.swatch, $0.weight / denominator, $0.lines, $0.id, $0.title, $0.meta) }, top: y)
            return
        }
        // Names beside parts lower than them take one line each.
        if Style.refined, segments.contains(where: { $0.weight / denominator * (height - (y - top)) < Self.blockHeight($0.lines) }) {
            for i in segments.indices where segments[i].lines.count > 1 {
                var line = segments[i].lines[0]
                line.text = segments[i].lines.map(\.text).joined(separator: " · ")
                line.bold = false
                segments[i].lines = [line]
            }
        }
        // Parts of a refined bar stand apart by a hairline of the page.
        let between = Style.refined ? 2.0 : 0
        switch orientation {
        case .horizontal:
            let barH = min(96, height - (y - top) - legendH - 16)
            guard barH >= 24 else { throw overflow("the proportion strip") }
            var x = left
            for s in segments {
                let w = s.weight / denominator * width
                var children: [SceneElement] = []
                chip(s.swatch, x: x, y: y, width: w, height: barH, radius: 0, missingText: "UNASSIGNED", into: &children)
                // Legend below, aligned to the segment start; narrow segments keep their own column width.
                _ = labelBlock(s.lines, x: x + 2, top: y + barH + 10, maxWidth: max(w - 6, 0), into: &children)
                summary.append(s.title)
                group(s.id, title: s.title, metadata: s.meta, children: children)
                x += w
            }
            y += barH
        case .vertical:
            let barW = min(140, width * 0.3)
            let barH = height - (y - top)
            guard barH >= 24 * Double(segments.count) / 2 else { throw overflow("the proportion strip") }
            // Label tops: centred on their segment, then pushed apart (down, then up from the bottom).
            var centres: [Double] = []
            var tops: [Double] = []
            var cursor = y
            for s in segments {
                let h = s.weight / denominator * barH
                centres.append(cursor + h / 2)
                tops.append(cursor + h / 2 - Self.blockHeight(s.lines) / 2)
                cursor += h
            }
            for i in tops.indices.dropFirst() { tops[i] = max(tops[i], tops[i - 1] + Self.blockHeight(segments[i - 1].lines) + 4) }
            if let lastIndex = tops.indices.last {
                tops[lastIndex] = min(tops[lastIndex], top + height - Self.blockHeight(segments[lastIndex].lines))
                for i in tops.indices.dropLast().reversed() { tops[i] = min(tops[i], tops[i + 1] - Self.blockHeight(segments[i].lines) - 4) }
            }
            var sy = y
            for (i, s) in segments.enumerated() {
                let h = s.weight / denominator * barH
                var children: [SceneElement] = []
                chip(s.swatch, x: left, y: sy, width: barW, height: max(1, h - between), radius: Style.refined ? 6 : 0, missingText: h >= 20 && !Style.refined ? "UNASSIGNED" : "", into: &children)
                let block = Self.blockHeight(s.lines)
                children.append(.line(SceneLine(x1: left + barW + 4, y1: centres[i], x2: left + barW + 16, y2: tops[i] + block / 2, stroke: SceneStroke(color: Style.rule))))
                _ = labelBlock(s.lines, x: left + barW + 22, top: tops[i], maxWidth: width - barW - 22, into: &children)
                summary.append(s.title)
                group(s.id, title: s.title, metadata: s.meta, children: children)
                sy += h
            }
        }
    }

    // MARK: Gradients (CG03)

    /// SVG stops for the path. Encoded sRGB paths are exact; linear-light paths
    /// get `subdivisions` stops per interval and their largest deviation is reported.
    mutating func gradientFill(_ g: ResolvedGradient, vertical: Bool) throws(ColorGraphicsError) -> SceneGradient {
        var stops: [SceneGradient.Stop] = []
        switch g.interpolation {
        case .srgbEncoded:
            stops = g.stops.map { SceneGradient.Stop(offset: $0.position, color: $0.value.hex) }
        case .srgbLinear:
            let subdivisions = 32
            var worst = 0.0
            for (a, b) in zip(g.stops, g.stops.dropFirst()) {
                for k in 0..<subdivisions {
                    let t0 = a.position + (b.position - a.position) * Double(k) / Double(subdivisions)
                    let t1 = a.position + (b.position - a.position) * Double(k + 1) / Double(subdivisions)
                    let v0 = try g.value(at: t0), v1 = try g.value(at: t1), mid = try g.value(at: (t0 + t1) / 2)
                    for c in 0..<3 { worst = max(worst, abs((v0.components[c] + v1.components[c]) / 2 - mid.components[c]) * 255) }
                    stops.append(SceneGradient.Stop(offset: t0, color: v0.hex))
                }
            }
            stops.append(SceneGradient.Stop(offset: 1, color: g.stops.last!.value.hex))
            diagnostics.append(ColorDiagnostic(.note, .gradientApproximation, at: "/input/interpolation",
                                               "srgb-linear drawn as \(stops.count) encoded-sRGB stops; largest midpoint deviation \(formatNumber(worst, digits: 2))/255"))
        }
        return SceneGradient(vertical: vertical, stops: stops)
    }

    func interpolationCaption(_ g: ResolvedGradient) -> String {
        switch g.interpolation {
        case .srgbEncoded: "Interpolation: encoded sRGB (srgb-encoded), drawn exactly"
        case .srgbLinear: "Interpolation: linear-light sRGB (srgb-linear), drawn with 32 stops per interval"
        }
    }

    mutating func gradientBar(_ g: ResolvedGradient, orientation: Orientation, showStops: Bool, ticks: [Double]) throws(ColorGraphicsError) {
        let fill = try gradientFill(g, vertical: orientation == .vertical)
        let captionH = noteHeight
        // A refined bar marks a stop beside it instead of drawing a line through its colours.
        let refined = Style.refined, corner = refined ? 10.0 : 0
        let ticks = refined && showStops ? ticks.filter { t in !g.stops.contains { abs($0.position - t) < 1e-9 } } : ticks
        var bar: [SceneElement] = []
        let stopLines: [[LabelLine]] = g.stops.map { lines([$0.swatch.text(.name), $0.value.hex, placeText($0.position, plain: "at ")]) }
        // Names that would touch stand on further levels of a refined horizontal bar.
        var levels = g.stops.map { _ in 0 }
        if refined, showStops, orientation == .horizontal {
            var ends: [Double] = []
            for i in g.stops.indices {
                let w = stopLines[i].map { Style.width(of: $0.text, size: $0.size, bold: $0.bold) }.max() ?? 0
                let x = left + g.stops[i].position * width
                let start = i == 0 ? x : i == g.stops.count - 1 ? x - w : x - w / 2
                let level = ends.firstIndex { $0 + 10 <= start } ?? ends.count
                if level == ends.count { ends.append(start + w) } else { ends[level] = start + w }
                levels[i] = level
            }
        }
        let blockH = stopLines.map(Self.blockHeight).max() ?? 0
        let stopH = showStops ? blockH + 10 : 0
        // The second level stands below the bar.
        let belowH = levels.contains { $0 > 0 } ? blockH + 10 : 0
        if (levels.max() ?? 0) > 1 { throw overflow("the names of \(g.stops.count) stops") }
        switch orientation {
        case .horizontal:
            let tickH = max(ticks.isEmpty ? 0 : 26.0, belowH)
            let barH = min(refined ? 96 : 140, height - stopH - tickH - captionH)
            guard barH >= 24 else { throw overflow("the gradient bar") }
            let y0 = top + (height - stopH - tickH - captionH - barH) / 2 + stopH
            bar.append(.rect(SceneRect(x: left, y: y0, width: width, height: barH, cornerRadius: corner, fill: .gradient(fill), stroke: Style.chipStroke)))
            elements.append(.group(SceneGroup(id: uniqueID("gradient"), title: "Gradient path", metadata: [.init("interpolation", g.interpolation.rawValue)], children: bar)))
            if showStops {
                for (i, s) in g.stops.enumerated() {
                    let x = left + s.position * width
                    let anchor: TextAnchor = i == 0 ? .start : i == g.stops.count - 1 ? .end : .middle
                    let below = levels[i] > 0, edge = min(max(x, left + 0.5), left + width - 0.5)
                    var children: [SceneElement] = [.line(refined
                        ? SceneLine(x1: edge, y1: below ? y0 + barH + 3 : y0 - 8, x2: edge, y2: below ? y0 + barH + 8 : y0 - 3, stroke: SceneStroke(color: Style.muted, opacity: 0.6))
                        : SceneLine(x1: x, y1: y0 - 6, x2: x, y2: y0 + barH, stroke: SceneStroke(color: Style.ink, width: 1.5)))]
                    var ly = below ? y0 + barH + 12 : y0 - stopH
                    for line in stopLines[i] {
                        children.append(text(line.text, x: x, baseline: ly + line.size * 0.95, size: line.size, bold: line.bold, color: line.color, anchor: anchor))
                        ly += Style.lineHeight(line.size)
                    }
                    let title = "Stop \(i + 1) at \(formatNumber(s.position)): \(describe(s.swatch))"
                    summary.append(title)
                    group("stop-\(i + 1)-\(s.swatch.swatch.id)", title: title, metadata: [.init("position", formatNumber(s.position, digits: 9))] + metadata(s.swatch), children: children)
                }
            }
            for t in ticks {
                let x = left + t * width
                // A name below the bar already tells the place.
                if zip(g.stops, levels).contains(where: { $1 > 0 && abs(left + $0.position * width - x) < 70 }) { continue }
                elements.append(.line(SceneLine(x1: x, y1: y0 + barH, x2: x, y2: y0 + barH + 6, stroke: SceneStroke(color: refined ? Style.rule : Style.ink))))
                elements.append(text(placeText(t), x: x, baseline: y0 + barH + 20, size: 11, color: Style.muted,
                                     anchor: t == 0 ? .start : t == 1 ? .end : .middle))
            }
            _ = noteBlock([caption(interpolationCaption(g), y: 0)], top: refined ? y0 + barH + tickH + 12 : top + height - captionH + 6)
        case .vertical:
            let barW = min(refined ? 96 : 160, width * 0.35)
            let tickW = ticks.isEmpty ? 0 : 64.0
            let barH = height - captionH
            let x0 = left + tickW
            bar.append(.rect(SceneRect(x: x0, y: top, width: barW, height: barH, cornerRadius: corner, fill: .gradient(fill), stroke: Style.chipStroke)))
            elements.append(.group(SceneGroup(id: uniqueID("gradient"), title: "Gradient path", metadata: [.init("interpolation", g.interpolation.rawValue)], children: bar)))
            if showStops {
                for (i, s) in g.stops.enumerated() {
                    let y = top + s.position * barH
                    let block = Self.blockHeight(stopLines[i])
                    let ly = min(max(y - block / 2, top), top + barH - block)
                    var children: [SceneElement] = [.line(SceneLine(x1: refined ? x0 + barW + 3 : x0, y1: y, x2: x0 + barW + 10, y2: y,
                                                                            stroke: refined ? SceneStroke(color: Style.muted, opacity: 0.6) : SceneStroke(color: Style.ink, width: 1.5)))]
                    _ = labelBlock(stopLines[i], x: x0 + barW + 16, top: ly, maxWidth: width - tickW - barW - 16, into: &children)
                    let title = "Stop \(i + 1) at \(formatNumber(s.position)): \(describe(s.swatch))"
                    summary.append(title)
                    group("stop-\(i + 1)-\(s.swatch.swatch.id)", title: title, metadata: [.init("position", formatNumber(s.position, digits: 9))] + metadata(s.swatch), children: children)
                }
            }
            for t in ticks {
                let y = top + t * barH
                elements.append(.line(SceneLine(x1: x0 - 6, y1: y, x2: x0, y2: y, stroke: SceneStroke(color: refined ? Style.rule : Style.ink))))
                let baseline = t == 0 ? y + 10 : t == 1 ? y - 2 : y + 4
                elements.append(text(placeText(t), x: x0 - 10, baseline: baseline, size: 11, color: Style.muted, anchor: .end))
            }
            _ = noteBlock([caption(interpolationCaption(g), y: 0)], top: top + height - captionH + 6)
        }
    }

    mutating func gradientSamples(_ g: ResolvedGradient, samples: [GradientSample], labels: [LabelField], orientation: Orientation) throws(ColorGraphicsError) {
        let captionH = noteHeight
        let refH = Style.refined ? 12.0 : 18
        let fill = try gradientFill(g, vertical: false)
        elements.append(.group(SceneGroup(id: uniqueID("gradient"), title: "Gradient path the samples are taken from",
                                          metadata: [.init("interpolation", g.interpolation.rawValue)],
                                          children: [.rect(SceneRect(x: left, y: top, width: width, height: refH, cornerRadius: Style.refined ? 6 : 0, fill: .gradient(fill), stroke: Style.chipStroke))])))
        for s in samples {
            let x = left + s.position * width
            let mark = Style.refined ? min(max(x, left + 0.5), left + width - 0.5) : x
            elements.append(.line(SceneLine(x1: mark, y1: top + refH + (Style.refined ? 3 : 0), x2: mark, y2: top + refH + 8,
                                            stroke: Style.refined ? SceneStroke(color: Style.muted, opacity: 0.6) : SceneStroke(color: Style.ink, width: 1.5))))
        }
        let items = samples.enumerated().map { i, s in
            let values = labels.map { f -> String in
                switch f {
                case .position: placeText(s.position)
                case .rgb: s.value.rgbText
                default: s.value.hex
                }
            }
            let swatch = ResolvedSwatch(swatch: Swatch(id: "sample-\(i + 1)", value: .color(s.value.color)), appearance: .color(s.value))
            return (swatch: Optional(swatch), lines: lines(values), id: "sample-\(i + 1)",
                    title: "Sample \(i + 1) at t = \(formatNumber(s.position)): \(s.value.hex)",
                    meta: [SceneGroup.Metadata("position", formatNumber(s.position, digits: 9)), .init("hex", s.value.hex)])
        }
        let y0 = top + refH + 20
        try strip(items, orientation: orientation, top: y0, height: height - (y0 - top) - captionH)
        _ = noteBlock([caption(interpolationCaption(g) + " · \(samples.count) samples", y: 0)], top: top + height - captionH + 6)
    }

    // MARK: Direct grid

    mutating func grid(_ cells: [[ResolvedSwatch?]], rowKeys: [String], columnKeys: [String], labels: [LabelField]) throws(ColorGraphicsError) {
        let gap = 10.0, headerH = 24.0
        let keyW = (rowKeys.map { Style.width(of: $0, size: 12, bold: true) }.max() ?? 0) + 16
        let rows = Double(cells.count), cols = Double(columnKeys.count)
        let colW = (width - keyW - gap * (cols - 1)) / cols
        let texts = compact(cells.flatMap { $0 }.map { c in lines(c.map { s in labels.map { s.text($0) } } ?? [Style.refined ? "Missing" : "Missing cell"]) }, width: colW)
        let labelH = Style.refined ? texts.map(Self.blockHeight).max() ?? 0 : Self.blockHeight(lines(labels.map { _ in "x" }))
        let chipH = Style.highest((height - headerH - gap * (rows - 1)) / rows - labelH - 6, width: colW * 0.7)
        let cellH = chipH + labelH + 6
        guard colW >= 48, chipH >= 20 else { throw overflow("a \(cells.count)×\(columnKeys.count) grid") }
        for (j, key) in columnKeys.enumerated() {
            elements.append(text(key, x: left + keyW + Double(j) * (colW + gap), baseline: top + 15, size: 12, bold: !Style.refined, color: Style.muted, maxWidth: colW))
        }
        for (i, row) in cells.enumerated() {
            let y = top + headerH + Double(i) * (cellH + gap)
            elements.append(text(rowKeys[i], x: left, baseline: y + chipH / 2 + 4, size: 12, bold: !Style.refined, color: Style.muted, maxWidth: keyW - 8))
            for (j, cell) in row.enumerated() {
                let x = left + keyW + Double(j) * (colW + gap)
                var children: [SceneElement] = []
                chip(cell, x: x, y: y, width: colW, height: chipH, missingText: Style.refined ? "" : "MISSING", into: &children)
                _ = labelBlock(texts[i * columnKeys.count + j], x: x, top: y + chipH + 6, maxWidth: colW, into: &children)
                var meta: [SceneGroup.Metadata] = [.init("row", rowKeys[i]), .init("column", columnKeys[j])]
                let title: String
                if let cell {
                    meta += metadata(cell)
                    title = "\(rowKeys[i]) / \(columnKeys[j]): " + describe(cell)
                } else {
                    meta.append(.init("state", "missing"))
                    title = "\(rowKeys[i]) / \(columnKeys[j]): missing cell"
                }
                summary.append(title)
                group("cell-\(i + 1)-\(j + 1)", title: title, metadata: meta, children: children)
            }
        }
    }

    // MARK: Tone scale

    mutating func toneScale(family: String, indexMeaning: String, steps: [ResolvedToneStep], orientation: Orientation, labels: [LabelField]) throws(ColorGraphicsError) {
        let head = captionBlock([LabelLine(text: family, bold: true, size: Style.headingSize, color: Style.ink), caption(indexMeaning, y: 0)], top: top) + 12
        summary.append("\(family): \(indexMeaning)")
        let items = steps.map { step in
            let values = labels.map { $0 == .index ? formatNumber(step.index, digits: 6) : step.swatch.text($0) }
            return (swatch: Optional(step.swatch), lines: lines(values), id: "step-\(formatNumber(step.index, digits: 6))-\(step.swatch.swatch.id)",
                    title: "\(family) \(formatNumber(step.index, digits: 6)): " + describe(step.swatch),
                    meta: [SceneGroup.Metadata("index", formatNumber(step.index, digits: 9))] + metadata(step.swatch))
        }
        try strip(items, orientation: orientation, top: top + head, height: height - head)
    }

    // MARK: Hue wheel

    mutating func hueWheel(entries: [HueEntry], relations: [HueRelation], radial: RadialPolicy, neutral: NeutralPolicy,
                           hueGuide: Bool, labels: [LabelField]) throws(ColorGraphicsError) {
        if Style.refined {
            try refinedHueWheel(entries: entries, relations: relations, radial: radial, neutral: neutral, hueGuide: hueGuide, labels: labels)
            return
        }
        let neutrals = entries.filter { $0.hsl.hue == nil }
        let listW = neutral == .separateList && !neutrals.isEmpty ? min(200, width * 0.3) : 0
        let side = min(height - 20, width - listW - (listW > 0 ? 16 : 0))
        let cx = left + side / 2, cy = top + side / 2
        let labelMargin = 70.0
        let ringR = side / 2 - labelMargin
        let dotR = 12.0
        guard ringR >= 60 else { throw overflow("the hue wheel") }
        func values(_ e: HueEntry) -> [String] {
            labels.map { $0 == .hue ? (e.hsl.hue.map(hueText) ?? "no hue") : e.swatch.text($0) }
        }
        if hueGuide {
            var guide: [SceneElement] = []
            let steps = 120
            for k in 0..<steps {
                let a0 = Double(k) * 360 / Double(steps), a1 = a0 + 360 / Double(steps)
                let c = HSLCoordinates.encodedSRGB(hue: a0 + 180 / Double(steps), saturation: 1, lightness: 0.5)
                let hex = SRGBCodec.value(color: .srgb(c[0], c[1], c[2]), components: c).hex
                guide.append(.path(ScenePath(commands: Self.sector(cx, cy, ringR + dotR + 6, ringR + dotR + 14, a0, min(a1 + 0.4, 360)), fill: .color(hex), stroke: nil)))
            }
            for a in stride(from: 0.0, to: 360, by: 90) {
                let p = Self.polar(cx, cy, ringR + dotR + 26, a)
                guide.append(text(formatNumber(a) + "°", x: p.x, baseline: p.y + 4, size: 10, color: Style.muted, anchor: .middle))
            }
            elements.append(.group(SceneGroup(id: uniqueID("hue-guide"), title: "Hue guide: HSL hue at saturation 1, lightness 0.5; 0° at the top, clockwise",
                                              metadata: [.init("model", "hsl-srgb"), .init("angle-convention", "0-top-clockwise")], children: guide)))
            diagnostics.append(ColorDiagnostic(.note, .gradientApproximation, at: "/parameters/hueGuide", "hue guide drawn as \(steps) sectors of 3°"))
        }
        elements.append(.circle(SceneCircle(cx: cx, cy: cy, r: ringR, fill: .none, stroke: SceneStroke(color: Style.rule, dash: [2, 3]))))

        // Positions first, so relations sit under the dots.
        var position: [String: (x: Double, y: Double)] = [:]
        var placed: [(entry: HueEntry, x: Double, y: Double, angle: Double?)] = []
        var centerIndex = 0
        for e in entries {
            if let hue = e.hsl.hue {
                let r = radial == .constantRing ? ringR : max(ringR * e.hsl.saturation, dotR + 4)
                let p = Self.polar(cx, cy, r, hue)
                position[e.swatch.swatch.id] = p
                placed.append((e, p.x, p.y, hue))
            } else if neutral == .center {
                let n = Double(neutrals.count)
                let p = (x: cx - (n - 1) * (dotR + 3) + Double(centerIndex) * (2 * dotR + 6), y: cy)
                centerIndex += 1
                position[e.swatch.swatch.id] = p
                placed.append((e, p.x, p.y, nil))
            }
        }
        for (i, r) in relations.enumerated() {
            guard let a = position[r.from], let b = position[r.to] else {
                throw ColorGraphicsError(.invalidValue, at: "/input/relations/\(i)", "a relation in the separate neutral list has no position on the wheel")
            }
            let children: [SceneElement] = [
                .line(SceneLine(x1: a.x, y1: a.y, x2: b.x, y2: b.y, stroke: SceneStroke(color: Style.ink, opacity: 0.7, width: 1.5, dash: [5, 4]))),
                text(r.label, x: (a.x + b.x) / 2, baseline: (a.y + b.y) / 2 - 6, size: 11, bold: true, color: Style.ink, anchor: .middle, maxWidth: side * 0.6),
            ]
            if case .text(var t) = children[1] {
                t.halo = true
                let title = "Relation \(r.from) – \(r.to): \(r.label)"
                summary.append(title)
                group("relation-\(i + 1)", title: title, metadata: [.init("from", r.from), .init("to", r.to), .init("note", "author annotation, not a harmony claim")],
                      children: [children[0], .text(t)])
            }
        }
        // Labels: right of the dot on the right half, left of it on the left half, nudged apart vertically.
        var labelSlots: [(index: Int, side: Int, y: Double, height: Double)] = []
        for (i, p) in placed.enumerated() {
            let h = Self.blockHeight(lines(values(p.entry)))
            let sideSign = p.angle.map { sin($0 * .pi / 180) >= 0 ? 1 : -1 } ?? 1
            labelSlots.append((i, sideSign, p.y - h / 2, h))
        }
        for sideSign in [-1, 1] {
            var last = -Double.infinity
            for k in labelSlots.indices.filter({ labelSlots[$0].side == sideSign }).sorted(by: { labelSlots[$0].y < labelSlots[$1].y }) {
                labelSlots[k].y = max(labelSlots[k].y, last + 2, top)
                last = labelSlots[k].y + labelSlots[k].height
            }
        }
        for slot in labelSlots {
            let p = placed[slot.index]
            var children: [SceneElement] = [.circle(SceneCircle(cx: p.x, cy: p.y, r: dotR, fill: .color(p.entry.swatch.appearance.value!.hex), stroke: Style.chipStroke))]
            let block = lines(values(p.entry))
            let lx = slot.side > 0 ? p.x + dotR + 8 : p.x - dotR - 8
            if abs((slot.y + slot.height / 2) - p.y) > 1 {
                children.append(.line(SceneLine(x1: p.x + Double(slot.side) * dotR, y1: p.y, x2: lx, y2: slot.y + slot.height / 2, stroke: SceneStroke(color: Style.rule))))
            }
            var ly = slot.y
            for line in block {
                var t = text(line.text, x: lx, baseline: ly + line.size * 0.95, size: line.size, bold: line.bold, color: line.color,
                             anchor: slot.side > 0 ? .start : .end, maxWidth: max(40, slot.side > 0 ? left + width - lx : lx - left))
                if case .text(var st) = t { st.halo = true; t = .text(st) }
                children.append(t)
                ly += Style.lineHeight(line.size)
            }
            var meta = metadata(p.entry.swatch)
            if let hue = p.entry.hsl.hue {
                meta += [.init("hsl-hue", formatNumber(hue, digits: 3)), .init("hsl-saturation", formatNumber(p.entry.hsl.saturation, digits: 4)),
                         .init("hsl-lightness", formatNumber(p.entry.hsl.lightness, digits: 4))]
            } else {
                meta.append(.init("hsl-hue", "none"))
            }
            let title = describe(p.entry.swatch) + (p.entry.hsl.hue.map { " at hue \(hueText($0))" } ?? " (no hue)")
            summary.append(title)
            group("hue-\(p.entry.swatch.swatch.id)", title: title, metadata: meta, children: children)
        }
        if listW > 0 {
            let x = left + width - listW
            elements.append(text("No hue (achromatic)", x: x, baseline: top + 14, size: Style.headingSize, bold: true, maxWidth: listW))
            var y = top + 28
            for e in neutrals {
                var children: [SceneElement] = []
                chip(e.swatch, x: x, y: y, width: 36, height: 36, radius: 4, into: &children)
                let block = lines(values(e))
                _ = labelBlock(block, x: x + 46, top: y + (36 - Self.blockHeight(block)) / 2, maxWidth: listW - 46, into: &children)
                let title = describe(e.swatch) + " (no hue)"
                summary.append(title)
                group("neutral-\(e.swatch.swatch.id)", title: title, metadata: metadata(e.swatch) + [.init("hsl-hue", "none")], children: children)
                y += 46
            }
            guard y <= top + height else { throw overflow("the neutral list") }
        }
    }

    // MARK: Hue spectrum

    mutating func hueSpectrum(_ h: HueSpectrumInput, samples: [HueSample], layout: SpectrumLayout, labels: [LabelField], showGuide: Bool) throws(ColorGraphicsError) {
        let end = h.startHue + h.spanDegrees
        let samplingText: String = switch h.sampling {
        case .discrete(let n, let e): "\(n) samples, " + (e == .includeBoth ? "both ends included" : "final end excluded")
        case .continuous: "continuous"
        }
        let captionLines = [caption("HSL hue \(formatNumber(h.startHue, digits: 1))° → \(formatNumber(end, digits: 1))° (\(h.spanDegrees > 0 ? "increasing" : "decreasing")) · S \(formatNumber(h.saturation)) · L \(formatNumber(h.lightness)) · \(samplingText)", y: 0),
                            caption("Digital hue order in sRGB, not a physical or wavelength spectrum.", y: 0)]
        let captionH = Style.showsNotes ? Self.blockHeight(captionLines) + 8 : 0
        if Style.showsNotes { _ = captionBlock(captionLines, top: top + height - captionH + 8) }
        summary.append(captionLines.map(\.text).joined(separator: " "))
        func values(_ s: HueSample) -> [String] {
            labels.map { f in
                switch f {
                case .hex: s.value.hex
                case .rgb: s.value.rgbText
                default: hueText(s.hue)
                }
            }
        }
        func meta(_ s: HueSample) -> [SceneGroup.Metadata] {
            [.init("t", formatNumber(s.t, digits: 9)), .init("hsl-hue", formatNumber(HSLCoordinates.normalized(s.hue), digits: 6)), .init("hex", s.value.hex)]
        }
        switch layout {
        case .swatchStrip:
            let items = samples.enumerated().map { i, s in
                (swatch: Optional(ResolvedSwatch(swatch: Swatch(id: "hue-\(i + 1)", value: .color(s.value.color)), appearance: .color(s.value))),
                 lines: lines(values(s)), id: "hue-\(i + 1)", title: "Hue \(hueText(s.hue)): \(s.value.hex)", meta: meta(s))
            }
            try strip(items, orientation: .horizontal, top: top, height: height - captionH)
        case .ring, .rainbowArc:
            let arc = layout == .rainbowArc
            // Layout angle of parameter t: a full ring uses the hue angle itself
            // (0° at the top, clockwise); an arc spreads t over −90°…+90°.
            func angle(_ t: Double) -> Double { arc ? -90 + 180 * t : HSLCoordinates.normalized(h.startHue) + 360 * t * (h.spanDegrees > 0 ? 1 : -1) }
            let labelSpace = 64.0
            let availH = height - captionH
            let outer: Double, cx: Double, cy: Double
            if arc {
                outer = min(width / 2 - labelSpace, availH - labelSpace - 10)
                cx = left + width / 2
                cy = top + labelSpace + outer
            } else {
                outer = min(width, availH) / 2 - labelSpace
                cx = left + width / 2
                cy = top + availH / 2
            }
            let inner = outer * (Style.refined ? 0.76 : arc ? 0.68 : 0.72)
            guard outer >= 60 else { throw overflow("the hue \(arc ? "arc" : "ring")") }
            func sectorCommands(_ t0: Double, _ t1: Double, overlap: Double) -> [PathCommand] {
                var a0 = angle(t0), a1 = angle(t1)
                if a1 < a0 { swap(&a0, &a1) }
                return Self.sector(cx, cy, inner, outer, a0, a1 + overlap)
            }
            switch h.sampling {
            case .continuous:
                let bands = Int(abs(h.spanDegrees).rounded(.up))
                var children: [SceneElement] = []
                for k in 0..<bands {
                    let t0 = Double(k) / Double(bands), t1 = Double(k + 1) / Double(bands)
                    let s = try ColorResolver.hueSample(h, t: (t0 + t1) / 2)
                    children.append(.path(ScenePath(commands: sectorCommands(t0, t1, overlap: k == bands - 1 ? 0 : 0.35), fill: .color(s.value.hex), stroke: nil)))
                }
                elements.append(.group(SceneGroup(id: uniqueID("hue-band"), title: "Continuous hue interval",
                                                  metadata: [.init("model", "hsl-srgb"), .init("bands", String(bands))], children: children)))
                diagnostics.append(ColorDiagnostic(.note, .gradientApproximation, at: "/input/sampling",
                                                   "continuous hue interval drawn as \(bands) bands of at most 1° hue, each filled at its midpoint"))
            case .discrete(let n, _):
                let step = 1 / Double(n)
                for (i, s) in samples.enumerated() {
                    // Each sample owns the angular cell centred on its own parameter.
                    let t0: Double, t1: Double
                    if arc {
                        t0 = Double(i) / Double(n); t1 = Double(i + 1) / Double(n)
                    } else {
                        t0 = s.t - step / 2; t1 = s.t + step / 2
                    }
                    var children: [SceneElement] = [.path(ScenePath(commands: sectorCommands(t0, t1, overlap: 0), fill: .color(s.value.hex), stroke: SceneStroke(color: SheetColors.current.background, width: 1.5)))]
                    let mid = angle((t0 + t1) / 2)
                    let p = Self.polar(cx, cy, outer + 10, mid)
                    let block = lines(values(s))
                    let anchor: TextAnchor = abs(sin(mid * .pi / 180)) < 0.25 ? .middle : sin(mid * .pi / 180) > 0 ? .start : .end
                    let blockH = Self.blockHeight(block)
                    var ly = cos(mid * .pi / 180) > 0.25 ? p.y - blockH : cos(mid * .pi / 180) < -0.25 ? p.y : p.y - blockH / 2
                    for line in block {
                        children.append(text(line.text, x: p.x, baseline: ly + line.size * 0.95, size: line.size, bold: line.bold, color: line.color, anchor: anchor))
                        ly += Style.lineHeight(line.size)
                    }
                    let title = "Hue \(hueText(s.hue)): \(s.value.hex)"
                    summary.append(title)
                    group("hue-\(i + 1)", title: title, metadata: meta(s), children: children)
                }
            }
            if showGuide {
                var guide: [SceneElement] = []
                let marks: [Double]
                if case .discrete = h.sampling, !arc {
                    marks = []
                } else {
                    let stepDeg = 45.0
                    var m: [Double] = []
                    var d = 0.0
                    while d <= abs(h.spanDegrees) + 1e-9 { m.append(d / abs(h.spanDegrees)); d += stepDeg }
                    if arc, m.last.map({ abs($0 - 1) > 1e-9 }) ?? true { m.append(1) }
                    if !arc { m.removeAll { abs($0 - 1) < 1e-9 } }
                    marks = m
                }
                for t in marks {
                    let a = angle(t)
                    let p0 = Self.polar(cx, cy, inner - 2, a), p1 = Self.polar(cx, cy, inner - 9, a), lp = Self.polar(cx, cy, inner - 22, a)
                    guide.append(.line(SceneLine(x1: p0.x, y1: p0.y, x2: p1.x, y2: p1.y, stroke: SceneStroke(color: Style.refined ? Style.muted : Style.ink, opacity: Style.refined ? 0.6 : 1))))
                    guide.append(text(hueText(h.startHue + h.spanDegrees * t), x: lp.x, baseline: lp.y + 4, size: 10, color: Style.muted, anchor: .middle))
                }
                if case .discrete = h.sampling, !arc, !Style.refined {
                    guide.append(.circle(SceneCircle(cx: cx, cy: cy, r: inner - 6, fill: .none, stroke: SceneStroke(color: Style.rule, dash: [2, 3]))))
                    guide.append(text("0° at top, clockwise", x: cx, baseline: cy + 4, size: 11, color: Style.muted, anchor: .middle))
                }
                elements.append(.group(SceneGroup(id: uniqueID("hue-guide"), title: "Hue guide", metadata: [.init("angle-convention", arc ? "arc-left-to-right" : "0-top-clockwise")], children: guide)))
            }
        }
    }
}
