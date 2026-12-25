// SPDX-License-Identifier: Apache-2.0
import ColorGraphicsCore

// CG03B image palette and CG03C contrast matrix layouts.

extension Layout {
    // MARK: Image palette (CG03B)

    mutating func imagePalette(image: BoundImage, result: PaletteExtractionResult, layout style: ImagePaletteLayout,
                               aspect: AspectPolicy, labels: [LabelField], showPopulation: Bool) throws(ColorGraphicsError) {
        let x = result.extraction
        let exact = x.algorithm == .histogramRGB8
        let shown = result.eligibleCount - result.residualCount
        var header = [
            LabelLine(text: Style.refined ? image.id : "Image palette: \(image.id)", bold: true, size: Style.headingSize, color: Style.ink),
            caption("\(x.algorithm.rawValue) \(PaletteExtraction.admittedVersion) · region \(x.regionText) · alpha ≥ \(x.minimumAlpha) · all pixels · srgb", y: 0),
            caption("\(result.eligibleCount) eligible · \(result.excludedCount) excluded · \(shown) shown · \(result.residualCount) not shown · counts are \(result.populationMeaning)", y: 0),
        ]
        if !exact {
            header.append(caption("Colours are population-weighted cluster means, not pixels of that exact value", y: 0))
        }
        let titleH = captionBlock([header[0]], top: top)
        let headerH = titleH + noteBlock(Array(header.dropFirst()), top: top + titleH) + (Style.refined ? 10 : 14)
        summary.append("Image \(image.id), \(image.width)×\(image.height) px, region \(x.regionText): \(result.eligibleCount) eligible, \(result.excludedCount) excluded")

        // Palette entries, residual last.
        struct Entry { var fill: SceneFill; var stroke: SceneStroke; var count: Int; var lines: [LabelLine]; var id: String; var title: String; var meta: [SceneGroup.Metadata]; var missing: String }
        func share(_ c: Int) -> String { formatNumber(Double(c) / Double(result.eligibleCount) * 100, digits: 1) + " %" }
        func population(_ c: Int) -> String { exact ? "\(c) px" : "\(c) in cluster" }
        var entries: [Entry] = result.colors.map { c in
            let values = labels.map { f -> String in
                switch f {
                case .hex: c.rgb.hex
                case .rgb: c.value.rgbText
                case .population: population(c.count)
                case .share: share(c.count)
                case .rank: "#\(c.rank)"
                default: ""
                }
            }
            let title = "#\(c.rank) \(c.rgb.hex): \(population(c.count)) of \(result.eligibleCount) eligible (\(share(c.count)))"
            var meta: [SceneGroup.Metadata] = [.init("rank", String(c.rank)), .init("hex", c.rgb.hex), .init("count", String(c.count)),
                                              .init("eligible", String(result.eligibleCount)), .init("population", result.populationMeaning)]
            if !exact { meta.append(.init("cluster-members", String(c.members))) }
            return Entry(fill: .color(c.rgb.hex), stroke: Style.chipStroke, count: c.count, lines: lines(values),
                         id: "color-\(c.rank)-\(c.rgb.hex.dropFirst())", title: title, meta: meta, missing: "")
        }
        if result.residualCount > 0 {
            let values = labels.compactMap { f -> String? in
                switch f {
                case .hex: "Not shown"
                case .population: population(result.residualCount)
                case .share: share(result.residualCount)
                default: nil
                }
            }
            entries.append(Entry(fill: .unavailable, stroke: Style.refined ? Style.chipStroke : Style.missingStroke, count: result.residualCount,
                                 lines: lines(values.isEmpty ? ["Not shown"] : values), id: "residual",
                                 title: "Not shown: \(result.residualCount) of \(result.eligibleCount) eligible (\(share(result.residualCount)))",
                                 meta: [.init("residual", String(result.residualCount)), .init("eligible", String(result.eligibleCount))],
                                 missing: Style.refined ? "" : "NOT SHOWN"))
        }
        let labelH = entries.map { Self.blockHeight($0.lines) }.max() ?? 0
        let barH: Double = showPopulation ? (Style.refined ? 4 : 6) : 0

        // Image box and palette box.
        let y0 = top + headerH
        let available = height - headerH
        let imageBox: (x: Double, y: Double, w: Double, h: Double)
        let paletteBox: (x: Double, y: Double, w: Double, h: Double)
        let hatched = result.excludedCount > 0, outlined = aspect == .fit && result.region != PixelRegion(x: 0, y: 0, width: image.width, height: image.height)
        let noteH = Style.showsNotes || hatched || outlined ? Style.lineHeight(11) + 6 : 0
        switch style {
        case .imageAbove:
            let ih = (available * 0.5).rounded(.down)
            imageBox = (left, y0, width, ih - noteH)
            paletteBox = (left, y0 + ih + 8, width, available - ih - 8)
        case .imageBeside:
            let iw = (width * 0.42).rounded(.down)
            imageBox = (left, y0, iw, available - noteH)
            paletteBox = (left + iw + 28, y0, width - iw - 28, available)
        }
        try sourceImage(image, result: result, aspect: aspect, box: imageBox)

        let n = Double(entries.count)
        let gap = Style.gap
        for (i, e) in entries.enumerated() {
            var children: [SceneElement] = []
            let shareW: Double
            switch style {
            case .imageAbove:
                let colW = (paletteBox.w - gap * (n - 1)) / n
                let chipH = min(paletteBox.h - labelH - barH - 16, 120)
                guard colW >= 40, chipH >= 24 else { throw overflow("a palette of \(entries.count) colours") }
                let cx = paletteBox.x + Double(i) * (colW + gap)
                children.append(.rect(SceneRect(x: cx, y: paletteBox.y, width: colW, height: chipH, cornerRadius: Style.corner, fill: e.fill, stroke: e.stroke)))
                if !e.missing.isEmpty, chipH >= 20 {
                    children.append(text(e.missing, x: cx + colW / 2, baseline: paletteBox.y + chipH / 2 + 4, size: 10, bold: true,
                                         color: Style.muted, anchor: .middle, maxWidth: colW - 8))
                }
                var ly = paletteBox.y + chipH + 6
                if showPopulation {
                    shareW = colW * Double(e.count) / Double(result.eligibleCount)
                    children.append(.rect(SceneRect(x: cx, y: ly, width: colW, height: barH, cornerRadius: Style.refined ? barH / 2 : 0, fill: .color(SheetColors.current.track), stroke: nil)))
                    children.append(.rect(SceneRect(x: cx, y: ly, width: shareW, height: barH, cornerRadius: Style.refined ? barH / 2 : 0, fill: .color(Style.muted), stroke: nil)))
                    ly += barH + 6
                }
                _ = labelBlock(e.lines, x: cx, top: ly, maxWidth: colW, into: &children)
            case .imageBeside:
                let rowH = min((paletteBox.h - gap * (n - 1)) / n, 96)
                let chipW = min(paletteBox.w * 0.4, 140)
                guard rowH >= max(28, labelH + barH + 4) else { throw overflow("a palette of \(entries.count) colours") }
                let ry = paletteBox.y + Double(i) * (rowH + gap)
                children.append(.rect(SceneRect(x: paletteBox.x, y: ry, width: chipW, height: rowH, cornerRadius: Style.corner, fill: e.fill, stroke: e.stroke)))
                if !e.missing.isEmpty {
                    children.append(text(e.missing, x: paletteBox.x + chipW / 2, baseline: ry + rowH / 2 + 4, size: 10, bold: true,
                                         color: Style.muted, anchor: .middle, maxWidth: chipW - 8))
                }
                let lx = paletteBox.x + chipW + 16, lw = paletteBox.w - chipW - 16
                let blockH = Self.blockHeight(e.lines) + (showPopulation ? barH + 6 : 0)
                var ly = ry + (rowH - blockH) / 2
                ly += labelBlock(e.lines, x: lx, top: ly, maxWidth: lw, into: &children) + 4
                if showPopulation {
                    let trackW = min(lw, 200)
                    shareW = trackW * Double(e.count) / Double(result.eligibleCount)
                    children.append(.rect(SceneRect(x: lx, y: ly, width: trackW, height: barH, cornerRadius: Style.refined ? barH / 2 : 0, fill: .color(SheetColors.current.track), stroke: nil)))
                    children.append(.rect(SceneRect(x: lx, y: ly, width: shareW, height: barH, cornerRadius: Style.refined ? barH / 2 : 0, fill: .color(Style.muted), stroke: nil)))
                }
            }
            summary.append(e.title)
            group(e.id, title: e.title, metadata: e.meta, children: children)
        }
    }

    /// The bound pixels as merged runs. Excluded pixels are hatched; with
    /// `fit` the analysed region is outlined, with `analyzedCrop` only it is drawn.
    mutating func sourceImage(_ image: BoundImage, result: PaletteExtractionResult, aspect: AspectPolicy,
                              box: (x: Double, y: Double, w: Double, h: Double)) throws(ColorGraphicsError) {
        let full = PixelRegion(x: 0, y: 0, width: image.width, height: image.height)
        let shown = aspect == .analyzedCrop ? result.region : full
        let scale = min(box.w / Double(shown.width), box.h / Double(shown.height))
        guard scale >= 2 else { throw overflow("the source image") }
        let h = scale * Double(shown.height)
        let ox = box.x, oy = Style.refined ? box.y.rounded() : (box.y + (box.h - h) / 2).rounded()
        func edgeX(_ k: Int) -> Double { (ox + Double(k) * scale).rounded() }
        func edgeY(_ k: Int) -> Double { (oy + Double(k) * scale).rounded() }
        let r = result.region
        func inRegion(_ px: Int, _ py: Int) -> Bool { px >= r.x && px < r.x + r.width && py >= r.y && py < r.y + r.height }
        func excluded(_ p: RGBA8) -> Bool { p.a == 0 || Int(p.a) < result.extraction.minimumAlpha }
        var children: [SceneElement] = []
        for py in shown.y..<(shown.y + shown.height) {
            var px = shown.x
            while px < shown.x + shown.width {
                let p = image[px, py]
                var end = px + 1
                while end < shown.x + shown.width, image[end, py] == p { end += 1 }
                let fill: SceneFill = excluded(p) ? .unavailable : .color(p.rgb.hex)
                // Cell edges snap to whole units, so neighbouring runs share exact edges and anti-aliasing leaves no seams.
                let x0 = edgeX(px - shown.x), x1 = edgeX(end - shown.x), y0 = edgeY(py - shown.y), y1 = edgeY(py + 1 - shown.y)
                children.append(.rect(SceneRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0, cornerRadius: 0, fill: fill, stroke: nil)))
                px = end
            }
        }
        children.append(.rect(SceneRect(x: ox, y: oy, width: edgeX(shown.width) - ox, height: edgeY(shown.height) - oy, cornerRadius: 0, fill: .none, stroke: Style.chipStroke)))
        if aspect == .fit, r != full {
            // Dim what is not analysed, then outline the region.
            for py in 0..<image.height {
                for px in 0..<image.width where !inRegion(px, py) {
                    children.append(.rect(SceneRect(x: edgeX(px), y: edgeY(py), width: edgeX(px + 1) - edgeX(px), height: edgeY(py + 1) - edgeY(py),
                                                    cornerRadius: 0, fill: .color(SheetColors.current.background), stroke: nil)))
                }
            }
            children.append(.rect(SceneRect(x: edgeX(r.x), y: edgeY(r.y), width: edgeX(r.x + r.width) - edgeX(r.x),
                                            height: edgeY(r.y + r.height) - edgeY(r.y), cornerRadius: 0, fill: .none,
                                            stroke: SceneStroke(color: Style.ink, width: Style.refined ? 1.5 : 2, dash: Style.refined ? [4, 3] : [6, 4]))))
        }
        var note = aspect == .analyzedCrop ? "Shown: analysed region \(r.text) of \(image.width)×\(image.height) px"
            : "Shown: full image \(image.width)×\(image.height) px" + (r != full ? ", analysed region outlined" : "")
        if result.excludedCount > 0 { note += " · hatched: excluded (alpha < \(result.extraction.minimumAlpha))" }
        if !Style.showsNotes {
            summary.append(note)
            // What the drawing marks still needs its key.
            note = [aspect == .fit && r != full ? "Outlined: analysed region" : nil,
                    result.excludedCount > 0 ? "Hatched: excluded" : nil].compactMap { $0 }.joined(separator: " · ")
        }
        if !note.isEmpty { children.append(text(note, x: box.x, baseline: oy + h + 6 + 11, size: 11, color: Style.muted, maxWidth: box.w, path: "/input/imageID")) }
        var meta: [SceneGroup.Metadata] = [.init("image-id", image.id), .init("width", String(image.width)), .init("height", String(image.height)),
                                          .init("region", r.text), .init("aspect", aspect.rawValue)]
        if let source = image.source { meta.append(.init("source", source)) }
        group("image-\(image.id)", title: "Source image \(image.id), \(image.width)×\(image.height) px", metadata: meta, children: children)
    }

    // MARK: Contrast matrix (CG03C)

    func ratioText(_ p: ContrastPair) -> String { p.ratio.map { (Style.refined ? "" : "Ratio ") + ContrastMetric.displayText($0) } ?? (Style.refined ? "No ratio" : "No ratio (no literal colour)") }

    func verdictText(_ p: ContrastPair, _ c: ContrastCriterion?) -> String? {
        guard let c else { return nil }
        guard let met = p.meetsCriterion else { return "Not assessed" }
        return (met ? "Meets " : "Below ") + (Style.refined ? c.level.rawValue : "\(c.level.rawValue) \(c.textSize.rawValue)")
    }

    mutating func contrastMatrix(pairs: [[ContrastPair]], criterion: ContrastCriterion?, layout style: ContrastLayout,
                                 labels: [LabelField], showCriterion: Bool) throws(ColorGraphicsError) {
        var header = [LabelLine(text: Style.refined ? "Contrast" : "Contrast ratios · WCAG 2.2 relative luminance (candidate-1, opaque sRGB)", bold: true,
                                size: Style.headingSize, color: Style.ink)]
        if Style.refined {
            if let criterion, showCriterion {
                header.append(caption("WCAG 2.2 \(criterion.level.rawValue), \(criterion.textSize.rawValue) text: at least \(formatNumber(criterion.threshold)):1", y: 0, size: 12))
            }
        } else {
            header.append(caption(criterion.map { "Criterion: " + $0.summary } ?? "No criterion selected: ratios only, no verdict", y: 0))
        }
        let headerH = captionBlock(header, top: top) + 12
        let footer = [caption("Ratios are truncated to two decimals; verdicts compare the exact value. Not an accessibility certification:", y: 0, size: 10.5),
                      caption("font, weight, size in use, state and surroundings are not checked.", y: 0, size: 10.5)]
        let footerH = Style.showsNotes ? Self.blockHeight(footer) : 0
        _ = noteBlock(footer, top: top + height - footerH)

        let showRatio = labels.contains(.ratio)
        let showVerdict = showCriterion && labels.contains(.criterion) && criterion != nil
        let y0 = top + headerH, available = height - headerH - footerH - (Style.showsNotes ? 12 : 0)
        let flat = pairs.flatMap { $0 }
        switch style {
        case .pairCards:
            let n = flat.count
            let cols = n <= 3 ? n : Int(Double(n).squareRoot().rounded(.up))
            let rows = (n + cols - 1) / cols
            let gap = 16.0
            let cardW = (width - gap * Double(cols - 1)) / Double(cols)
            let cardH = (available - gap * Double(rows - 1)) / Double(rows)
            for (i, p) in flat.enumerated() {
                var values: [String] = []
                if labels.contains(.foreground) || labels.contains(.background) {
                    values.append([labels.contains(.foreground) ? p.foreground.text(.name) : nil,
                                   labels.contains(.background) ? "on " + p.background.text(.name) : nil].compactMap { $0 }.joined(separator: " "))
                }
                if showRatio { values.append(ratioText(p)) }
                if showVerdict, let v = verdictText(p, criterion) { values.append(v) }
                let block = lines(values)
                let sampleH = min(cardH - Self.blockHeight(block) - 10, Style.refined ? 132 : 180)
                guard cardW >= 120, sampleH >= 48 else { throw overflow("\(n) contrast cards") }
                let cx = left + Double(i % cols) * (cardW + gap), cy = y0 + Double(i / cols) * (cardH + gap)
                var children: [SceneElement] = []
                pairSample(p, x: cx, y: cy, w: cardW, h: sampleH, into: &children)
                _ = labelBlock(block, x: cx, top: cy + sampleH + 10, maxWidth: cardW, into: &children)
                emitPair(p, criterion: criterion, children: children)
            }
        case .matrix:
            let rowsN = Double(pairs.count), colsN = Double(pairs.first?.count ?? 0)
            let headW = min(150, width * 0.2), headH = 44.0
            let gap = Style.refined ? 12.0 : 8
            let cellW = (width - headW - gap * colsN) / colsN
            let cellH = Style.refined ? min((available - headH - gap * rowsN) / rowsN, 112) : (available - headH - gap * rowsN) / rowsN
            let infoLines = Style.refined ? (showRatio || showVerdict ? 1 : 0) : (showRatio ? 1 : 0) + (showVerdict ? 1 : 0)
            let infoH = infoLines == 0 ? 0 : Double(infoLines) * Style.lineHeight(Style.secondarySize) + 8
            guard cellW >= 90, cellH - infoH >= 32 else { throw overflow("a \(pairs.count) × \(pairs.first?.count ?? 0) contrast matrix") }
            // Background headers.
            for (j, p) in (pairs.first ?? []).enumerated() {
                let x = left + headW + gap + Double(j) * (cellW + gap)
                var children: [SceneElement] = []
                chip(p.background, x: x, y: y0, width: 18, height: 18, radius: Style.refined ? 5 : 3, missingText: "", into: &children)
                children.append(text(p.background.text(.name), x: x + 24, baseline: y0 + 14, size: Style.primarySize, bold: true, maxWidth: cellW - 24))
                children.append(text((Style.refined ? "" : "background · ") + p.background.text(.hex), x: x, baseline: y0 + 34, size: 10.5, color: Style.muted, maxWidth: cellW))
                group("background-\(p.background.swatch.id)", title: "Background \(describe(p.background))", metadata: metadata(p.background), children: children)
            }
            for (i, row) in pairs.enumerated() {
                let y = y0 + headH + gap + Double(i) * (cellH + gap)
                if let fg = row.first?.foreground {
                    var children: [SceneElement] = []
                    chip(fg, x: left, y: y + cellH / 2 - 21, width: 18, height: 18, radius: Style.refined ? 5 : 3, missingText: "", into: &children)
                    children.append(text(fg.text(.name), x: left + 24, baseline: y + cellH / 2 - 7, size: Style.primarySize, bold: true, maxWidth: headW - 30))
                    children.append(text((Style.refined ? "" : "text · ") + fg.text(.hex), x: left, baseline: y + cellH / 2 + 12, size: 10.5, color: Style.muted, maxWidth: headW - 6))
                    group("foreground-\(fg.swatch.id)", title: "Foreground \(describe(fg))", metadata: metadata(fg), children: children)
                }
                for (j, p) in row.enumerated() {
                    let x = left + headW + gap + Double(j) * (cellW + gap)
                    var children: [SceneElement] = []
                    pairSample(p, x: x, y: y, w: cellW, h: cellH - infoH, into: &children)
                    var ly = y + cellH - infoH + 4
                    if showRatio {
                        children.append(text(p.ratio.map(ContrastMetric.displayText) ?? "no ratio", x: x + 2, baseline: ly + Style.secondarySize,
                                             size: Style.primarySize, bold: true, maxWidth: cellW - 4))
                        ly += Style.lineHeight(Style.secondarySize)
                    }
                    if Style.refined, showVerdict, let v = verdictText(p, criterion) {
                        // Beside the ratio, at the right edge.
                        children.append(text(v, x: x + cellW - 2, baseline: y + cellH - infoH + 4 + Style.secondarySize, size: Style.secondarySize,
                                             color: Style.muted, anchor: .end, maxWidth: cellW - 4))
                    } else if showVerdict, let v = verdictText(p, criterion) {
                        children.append(text(v, x: x + 2, baseline: ly + Style.secondarySize, size: Style.secondarySize,
                                             color: p.meetsCriterion == true ? Style.ink : Style.muted, maxWidth: cellW - 4))
                    }
                    emitPair(p, criterion: criterion, children: children)
                }
            }
        }
    }

    /// The foreground as text and a bar on the background; hatched when a side has no colour.
    mutating func pairSample(_ p: ContrastPair, x: Double, y: Double, w: Double, h: Double, into out: inout [SceneElement]) {
        guard case .color(let fg) = p.foreground.appearance, case .color(let bg) = p.background.appearance else {
            out.append(.rect(SceneRect(x: x, y: y, width: w, height: h, cornerRadius: Style.corner, fill: .unavailable, stroke: Style.refined ? Style.chipStroke : Style.missingStroke)))
            out.append(text(Style.refined ? "No colour" : "NO LITERAL COLOUR", x: x + w / 2, baseline: y + h / 2 + 4, size: Style.refined ? 11 : 10, bold: !Style.refined, color: Style.muted,
                            anchor: .middle, maxWidth: w - 8))
            return
        }
        out.append(.rect(SceneRect(x: x, y: y, width: w, height: h, cornerRadius: Style.corner, fill: .color(bg.hex), stroke: Style.chipStroke)))
        let size = min(h * 0.42, w * 0.28, Style.refined ? 32 : 44).rounded()
        out.append(.text(SceneText(x: x + 12, y: y + h / 2 + size * 0.36, text: "Aa", size: size, bold: true, anchor: .start, color: fg.hex)))
        let sampleSize = min(13, size * 0.5)
        let sx = x + 12 + Style.width(of: "Aa", size: size, bold: true) + 10
        if x + w - 8 - sx >= 40 {
            out.append(text("Sample text", x: sx, baseline: y + h / 2 + sampleSize * 0.36, size: sampleSize, color: fg.hex, maxWidth: x + w - 8 - sx))
        }
    }

    mutating func emitPair(_ p: ContrastPair, criterion: ContrastCriterion?, children: [SceneElement]) {
        let fgName = p.foreground.text(.name), bgName = p.background.text(.name)
        var title = "\(fgName) on \(bgName): " + (p.ratio.map(ContrastMetric.displayText) ?? "no ratio")
        if let v = verdictText(p, criterion) { title += ", " + v.lowercased() }
        var meta: [SceneGroup.Metadata] = [.init("foreground", p.foreground.swatch.id), .init("background", p.background.swatch.id),
                                          .init("metric", "\(ContrastMetric.id)@\(ContrastMetric.version)")]
        if let r = p.ratio { meta.append(.init("ratio", formatNumber(r, digits: 6))) }
        if let c = criterion, let met = p.meetsCriterion {
            meta.append(.init("criterion", "wcag22-text \(c.level.rawValue) \(c.textSize.rawValue) ≥ \(formatNumber(c.threshold))"))
            meta.append(.init("meets", met ? "true" : "false"))
        }
        summary.append(title)
        group("pair-\(p.foreground.swatch.id)-on-\(p.background.swatch.id)", title: title, metadata: meta, children: children)
    }
}

// MARK: Colour-vision preview (CG05)

extension Layout {
    mutating func visionPreview(cells: [[VisionCell]], layout style: VisionLayout, labels: [LabelField], showMode: Bool) throws(ColorGraphicsError) {
        let header = [LabelLine(text: Style.refined ? "Colour vision" : "Colour-vision preview · \(MachadoModel.id) (\(MachadoModel.revision))", bold: true, size: Style.headingSize, color: Style.ink),
                      caption("Matrices on linear-light sRGB, clipped to the sRGB cube; severity as tabulated by the model", y: 0)]
        let titleH = captionBlock([header[0]], top: top)
        let headerH = titleH + noteBlock([header[1]], top: top + titleH) + 12
        let footer = [caption((Style.refined ? "Model: \(MachadoModel.id). " : "") + "A modelled approximation for one standard observer: not how every person with this deficiency sees,", y: 0, size: 10.5),
                      caption("no clinical assessment and no proof that a palette is safe for colour-blind readers.", y: 0, size: 10.5)]
        let footerH = Style.showsNotes ? Self.blockHeight(footer) : 0
        _ = noteBlock(footer, top: top + height - footerH)

        let modes = cells.map { $0[0].mode }
        let swatches = cells[0].map(\.swatch)
        func modeLines(_ m: VisionMode) -> [LabelLine] {
            var out: [String] = []
            if showMode || labels.contains(.mode) { out.append(m.label) }
            if labels.contains(.severity) || showMode, let s = m.severityText {
                if Style.refined, case .simulated(_, let severity) = m { out.append(severity >= 1 ? "Full" : formatNumber(severity * 100, digits: 0) + " %") } else { out.append(s) }
            }
            return lines(out.isEmpty ? [m.label] : out)
        }
        func swatchHead(_ s: ResolvedSwatch) -> [LabelLine] {
            var out: [String] = []
            if labels.contains(.name) { out.append(s.text(.name)) }
            if labels.contains(.id) { out.append(s.swatch.id) }
            return lines(out.isEmpty ? [s.text(.name)] : out)
        }
        let showHex = labels.contains(.hex)
        let hexH = showHex ? Style.lineHeight(Style.secondarySize) + 4 : 0
        let y0 = top + headerH, available = height - headerH - footerH - (Style.showsNotes ? 14 : 0)
        let gap = 10.0
        // Rows layout: modes are rows; columns layout: modes are columns.
        let rowItems = style == .rows ? modes.count : swatches.count
        let colItems = style == .rows ? swatches.count : modes.count
        let rowHeads = style == .rows ? modes.map(modeLines) : swatches.map(swatchHead)
        let colHeads = style == .rows ? swatches.map(swatchHead) : modes.map(modeLines)
        let headW = min(170, max(110, (rowHeads.flatMap { $0 }.map { Style.width(of: $0.text, size: $0.size, bold: $0.bold) }.max() ?? 0) + 12))
        let headH = (colHeads.map { Self.blockHeight($0) }.max() ?? 0) + 8
        let cellW = (width - headW - gap * Double(colItems)) / Double(colItems)
        let cellH = min((available - headH - gap * Double(rowItems)) / Double(rowItems), Style.refined ? max(32, min(120, cellW * 0.8)) + hexH : 120)
        guard cellW >= 44, cellH - hexH >= 22 else { throw overflow("a \(rowItems) × \(colItems) vision preview") }
        for (j, head) in colHeads.enumerated() {
            var out: [SceneElement] = []
            _ = labelBlock(head, x: left + headW + gap + Double(j) * (cellW + gap), top: y0, maxWidth: cellW, into: &out)
            elements += out
        }
        for (i, head) in rowHeads.enumerated() {
            var out: [SceneElement] = []
            let y = y0 + headH + gap + Double(i) * (cellH + gap)
            _ = labelBlock(head, x: left, top: y + (cellH - hexH - Self.blockHeight(head)) / 2, maxWidth: headW - 8, into: &out)
            elements += out
        }
        for (m, row) in cells.enumerated() {
            for (s, cell) in row.enumerated() {
                let (i, j) = style == .rows ? (m, s) : (s, m)
                let x = left + headW + gap + Double(j) * (cellW + gap)
                let y = y0 + headH + gap + Double(i) * (cellH + gap)
                var children: [SceneElement] = []
                let chipH = cellH - hexH
                if let v = cell.value {
                    children.append(.rect(SceneRect(x: x, y: y, width: cellW, height: chipH, cornerRadius: Style.corner, fill: .color(v.hex), stroke: Style.chipStroke)))
                } else {
                    children.append(.rect(SceneRect(x: x, y: y, width: cellW, height: chipH, cornerRadius: Style.corner, fill: .unavailable, stroke: Style.refined ? Style.chipStroke : Style.missingStroke)))
                    if chipH >= 20, cellW >= 60 {
                        children.append(text(Style.marker("NOT SIMULATED"), x: x + cellW / 2, baseline: y + chipH / 2 + 4, size: 9, bold: !Style.refined, color: Style.muted, anchor: .middle, maxWidth: cellW - 8))
                    }
                }
                if showHex {
                    children.append(text(cell.value?.hex ?? "—", x: x, baseline: y + chipH + 4 + Style.secondarySize, size: Style.secondarySize, color: Style.muted, maxWidth: cellW))
                }
                let modeText = [cell.mode.label, cell.mode.severityText].compactMap { $0 }.joined(separator: " ")
                let title = "\(cell.swatch.text(.name)), \(modeText): \(cell.value?.hex ?? "not simulated")"
                var meta: [SceneGroup.Metadata] = [.init("swatch-id", cell.swatch.swatch.id), .init("mode", modeText)]
                if let v = cell.value { meta.append(.init("hex", v.hex)) }
                if case .simulated = cell.mode { meta.append(.init("model", "\(MachadoModel.id)@\(MachadoModel.revision)")) }
                if cell.excursion > 1e-9 { meta.append(.init("clipped-by", formatNumber(cell.excursion, digits: 6))) }
                summary.append(title)
                group("vision-\(m + 1)-\(cell.swatch.swatch.id)", title: title, metadata: meta, children: children)
            }
        }
    }
}
