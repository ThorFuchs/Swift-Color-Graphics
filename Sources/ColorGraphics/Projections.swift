// SPDX-License-Identifier: Apache-2.0
import ColorGraphicsCore
import ColorKit

/// The CG02 colour graphics engine: request → spec → scene.
public enum ColorGraphicsEngine {
    /// The version of the scene output. It changes whenever an equal request
    /// can produce a different scene, so it belongs in every cache key.
    public static let version = "color-graphics-cg05.2"

    /// Resolves and lays out a request.
    public static func scene(for request: ColorRequest, in context: ColorContext, sheet: SheetColors? = nil,
                             finish: ColorFinish = .refined, showsNotes: Bool? = nil) throws(ColorGraphicsError) -> ColorScene {
        try scene(for: ColorResolver.resolve(request, in: context), sheet: sheet, finish: finish, showsNotes: showsNotes)
    }

    /// Lays out a resolved spec. Fails with
    /// ``ColorDiagnostic/Code/layoutOverflow`` when the frame is too small.
    ///
    /// - Parameters:
    ///   - sheet: The colours around the swatches; the neutral light sheet of the finish when nil.
    ///   - showsNotes: Whether the sheet names methods, sources and limits in small print. When nil, a plain
    ///     sheet does and a refined one leaves them to the document. ``ColorScene/summary`` always has them.
    public static func scene(for spec: ColorSpec, sheet: SheetColors? = nil, finish: ColorFinish = .refined,
                             showsNotes: Bool? = nil) throws(ColorGraphicsError) -> ColorScene {
        let sheet = sheet ?? (finish == .refined ? .refined : .light)
        let result = SheetFinish.$current.withValue(SheetFinish(finish: finish, showsNotes: showsNotes ?? (finish == .plain))) {
            SheetColors.$current.withValue(sheet) { () -> Result<ColorScene, ColorGraphicsError> in
                do throws(ColorGraphicsError) { return .success(try layOut(spec, sheet: sheet)) } catch { return .failure(error) }
            }
        }
        var scene = try result.get()
        if finish == .refined { scene.hugContent(padding: spec.frame.padding) }
        return scene
    }

    private static func layOut(_ spec: ColorSpec, sheet: SheetColors) throws(ColorGraphicsError) -> ColorScene {
        var layout = Layout(frame: spec.frame)
        let title: String
        switch spec.content {
        case .swatch(let s, let labels, let shape):
            title = "Colour swatch: \(s.text(.name))"
            try layout.swatch(s, labels: labels, shape: shape)
        case .palette(let entries, let groups, let style, let labels):
            title = "Colour palette: " + entries.map { $0.text(.name) }.joined(separator: ", ")
            try layout.palette(entries, groups: groups, style: style, labels: labels)
        case .table(let rows, let columns, let pageSize):
            title = "Colour table with \(rows.count) rows"
            try layout.table(rows, columns: columns, pageSize: pageSize)
        case .roleBoard(let schema, let mode, let groups, let pairs, let labels):
            title = "Colour roles of \(schema.id) v\(schema.version), mode \(mode.mode.id)"
            try layout.roleBoard(modeID: mode.mode.id, groups: groups, pairs: pairs, labels: labels)
        case .themeMatrix(let schema, let modes, let labels):
            title = "Theme matrix of \(schema.id) v\(schema.version): " + modes.map(\.mode.id).joined(separator: ", ")
            try layout.themeMatrix(schema: schema, modes: modes, labels: labels)
        case .proportionStrip(let basis, let denominator, let shares, let residual, let orientation, let labels):
            title = "Colour proportions: " + shares.map { "\($0.swatch.text(.name)) \(formatNumber($0.weight / denominator * 100, digits: 1)) %" }.joined(separator: ", ")
                + (residual > 0 ? ", unassigned \(formatNumber(residual / denominator * 100, digits: 1)) %" : "")
            try layout.proportion(basis: basis, denominator: denominator, shares: shares, residual: residual, orientation: orientation, labels: labels)
        case .gradientBar(let g, let orientation, let showStops, let ticks):
            title = "Colour gradient (\(g.interpolation.rawValue)): " + g.stops.map { $0.swatch.text(.name) }.joined(separator: " → ")
            try layout.gradientBar(g, orientation: orientation, showStops: showStops, ticks: ticks)
        case .gradientSamples(let g, let samples, let labels, let orientation):
            title = "\(samples.count) samples of a colour gradient (\(g.interpolation.rawValue)): " + g.stops.map { $0.swatch.text(.name) }.joined(separator: " → ")
            try layout.gradientSamples(g, samples: samples, labels: labels, orientation: orientation)
        case .grid(let cells, let rowKeys, let columnKeys, let labels):
            title = "Colour grid, \(rowKeys.count) × \(columnKeys.count)"
            try layout.grid(cells, rowKeys: rowKeys, columnKeys: columnKeys, labels: labels)
        case .toneScale(let family, let meaning, let steps, let orientation, let labels):
            title = "Tone scale \(family): " + steps.map { formatNumber($0.index, digits: 6) }.joined(separator: ", ")
            try layout.toneScale(family: family, indexMeaning: meaning, steps: steps, orientation: orientation, labels: labels)
        case .hueWheel(let entries, let relations, let radial, let neutral, let guide, let labels):
            title = "Hue wheel (HSL): " + entries.map { $0.swatch.text(.name) }.joined(separator: ", ")
            try layout.hueWheel(entries: entries, relations: relations, radial: radial, neutral: neutral, hueGuide: guide, labels: labels)
        case .hueSpectrum(let h, let samples, let style, let labels, let guide):
            title = "Hue spectrum (HSL) from \(formatNumber(h.startHue, digits: 1))° over \(formatNumber(h.spanDegrees, digits: 1))°"
            try layout.hueSpectrum(h, samples: samples, layout: style, labels: labels, showGuide: guide)
        case .imagePalette(let image, let result, let style, let aspect, let labels, let showPopulation):
            title = "Image palette of \(image.id) (\(result.extraction.algorithm.rawValue)): " + result.colors.map { "\($0.rgb.hex) \($0.count)" }.joined(separator: ", ")
                + (result.residualCount > 0 ? ", not shown \(result.residualCount)" : "") + " of \(result.eligibleCount)"
            try layout.imagePalette(image: image, result: result, layout: style, aspect: aspect, labels: labels, showPopulation: showPopulation)
        case .contrastMatrix(let pairs, let criterion, let style, let labels, let showCriterion):
            title = "Contrast ratios of \(pairs.count) foregrounds on \(pairs.first?.count ?? 0) backgrounds" + (criterion.map { ", " + $0.summary } ?? "")
            try layout.contrastMatrix(pairs: pairs, criterion: criterion, layout: style, labels: labels, showCriterion: showCriterion)
        case .visionPreview(let cells, let style, let labels, let showMode):
            title = "Colour-vision preview (\(MachadoModel.id)) of " + cells[0].map { $0.swatch.text(.name) }.joined(separator: ", ")
                + ": " + cells.map { [$0[0].mode.label, $0[0].mode.severityText].compactMap { $0 }.joined(separator: " ") }.joined(separator: ", ")
            try layout.visionPreview(cells: cells, layout: style, labels: labels, showMode: showMode)
        }
        return ColorScene(width: spec.frame.width, height: spec.frame.height, title: title,
                          summary: layout.summary.joined(separator: "\n"), elements: layout.elements,
                          diagnostics: spec.diagnostics + layout.diagnostics,
                          receipt: SceneReceipt(engineVersion: version, profile: spec.profile.rawValue,
                                                colorReference: ColorReference.identifier, outputProfile: SRGBCodec.outputProfile,
                                                fontProfile: Style.refined ? InterMetrics.profile : HelveticaMetrics.profile, unit: spec.frame.unit),
                          sheet: sheet)
    }
}

/// Presentation constants, with the colours of the sheet that is laid out.
enum Style {
    static var refined: Bool { SheetFinish.current.finish == .refined }
    static var showsNotes: Bool { SheetFinish.current.showsNotes }
    static var ink: String { SheetColors.current.ink }
    static var muted: String { SheetColors.current.muted }
    static var rule: String { SheetColors.current.rule }
    static var chipStroke: SceneStroke { SceneStroke(color: SheetColors.current.outline, opacity: refined ? 0.1 : 0.18, width: 1) }
    static var previewStroke: SceneStroke { SceneStroke(color: SheetColors.current.outline, opacity: 0.45, width: 1, dash: [4, 3]) }
    static var missingStroke: SceneStroke { SceneStroke(color: muted, opacity: 1, width: 1, dash: [4, 3]) }
    static let primarySize = 13.0
    static var secondarySize: Double { refined ? 12 : 11.5 }
    static var headingSize: Double { refined ? 15 : 13 }
    /// The corner of a swatch.
    static var corner: Double { refined ? 10 : 6 }
    static let gap = 12.0
    static func lineHeight(_ size: Double) -> Double { (size * (refined ? 1.38 : 1.3)).rounded() }

    static func width(of text: String, size: Double, bold: Bool = false) -> Double {
        refined ? InterMetrics.width(of: text, size: size, bold: bold) : HelveticaMetrics.width(of: text, size: size, bold: bold)
    }

    static func fit(_ text: String, maximumWidth: Double, size: Double, bold: Bool = false) -> (text: String, truncated: Bool) {
        HelveticaMetrics.shortened(text, to: maximumWidth) { width(of: $0, size: size, bold: bold) }
    }

    /// The word on a marker: capitals on a plain sheet, a quiet word on a refined one.
    static func marker(_ capitals: String) -> String {
        refined ? capitals.prefix(1) + capitals.dropFirst().lowercased() : capitals
    }

    /// The highest a swatch of this width gets on a refined sheet.
    static func highest(_ height: Double, width: Double) -> Double { refined ? min(height, max(width * 1.25, 24)) : height }
}

/// One line of a label block.
struct LabelLine {
    var text: String
    var bold: Bool
    var size: Double
    var color: String
}

struct Layout {
    let frame: ColorFrame
    var elements: [SceneElement] = []
    var diagnostics: [ColorDiagnostic] = []
    var summary: [String] = []
    private var usedIDs: Set<String> = []

    init(frame: ColorFrame) { self.frame = frame }

    var left: Double { frame.padding }
    var top: Double { frame.padding }
    var width: Double { frame.contentWidth }
    var height: Double { frame.contentHeight }

    func overflow(_ what: String) -> ColorGraphicsError {
        ColorGraphicsError(.layoutOverflow, at: "/frame", "\(what) does not fit a \(fmt(frame.width))×\(fmt(frame.height)) frame")
    }

    // MARK: Primitives

    mutating func uniqueID(_ base: String) -> String {
        let cleaned = String(base.unicodeScalars.map { s -> Character in
            switch s {
            case "a"..."z", "A"..."Z", "0"..."9", "-", "_": Character(s)
            default: "_"
            }
        })
        var id = cleaned, n = 2
        while !usedIDs.insert(id).inserted { id = "\(cleaned)-\(n)"; n += 1 }
        return id
    }

    mutating func text(_ s: String, x: Double, baseline: Double, size: Double, bold: Bool = false,
                       color: String = Style.ink, anchor: TextAnchor = .start, maxWidth: Double? = nil, path: String = "") -> SceneElement {
        var value = s
        if let maxWidth {
            let fitted = Style.fit(s, maximumWidth: max(0, maxWidth), size: size, bold: bold)
            if fitted.truncated {
                diagnostics.append(ColorDiagnostic(.note, .labelTruncated, at: path, "label \"\(s)\" shortened to fit \(fmt(maxWidth))"))
            }
            value = fitted.text
        }
        return .text(SceneText(x: x, y: baseline, text: value, size: size, bold: bold, anchor: anchor, color: color))
    }

    /// Draws a label block from its top edge; returns its height.
    mutating func labelBlock(_ lines: [LabelLine], x: Double, top: Double, maxWidth: Double, into out: inout [SceneElement]) -> Double {
        var y = top
        for line in lines {
            let lh = Style.lineHeight(line.size)
            out.append(text(line.text, x: x, baseline: y + line.size * 0.95, size: line.size, bold: line.bold,
                            color: line.color, maxWidth: maxWidth))
            y += lh
        }
        return y - top
    }

    static func blockHeight(_ lines: [LabelLine]) -> Double { lines.reduce(0) { $0 + Style.lineHeight($1.size) } }

    /// The coloured chip of a swatch, or the unavailable marker.
    mutating func chip(_ s: ResolvedSwatch?, x: Double, y: Double, width w: Double, height h: Double,
                       radius: Double = Style.corner, missingText: String = "UNAVAILABLE", into out: inout [SceneElement]) {
        let radius = Style.refined ? min(radius, w / 3, h / 3) : radius, missingText = Style.marker(missingText)
        switch s?.appearance {
        case .color(let v)?:
            out.append(.rect(SceneRect(x: x, y: y, width: w, height: h, cornerRadius: radius, fill: .color(v.hex), stroke: Style.chipStroke)))
        case .preview(let v)?:
            out.append(.rect(SceneRect(x: x, y: y, width: w, height: h, cornerRadius: radius, fill: .color(v.hex), stroke: Style.previewStroke)))
            if h >= 22, w >= 64 {
                out.append(text(Style.marker("PREVIEW"), x: x + 6, baseline: y + h - 6, size: 9, bold: true,
                                color: contrastingInk(v), maxWidth: w - 12))
            }
        case .unavailable?, nil:
            out.append(.rect(SceneRect(x: x, y: y, width: w, height: h, cornerRadius: radius, fill: .unavailable,
                                       stroke: s == nil && !Style.refined ? Style.missingStroke : Style.chipStroke)))
            if h >= 20, w >= 48, !missingText.isEmpty {
                let size = min(11, max(8, h / 4))
                out.append(text(missingText, x: x + w / 2, baseline: y + h / 2 + size * 0.35, size: size, bold: !Style.refined,
                                color: Style.muted, anchor: .middle, maxWidth: w - 8))
            }
        }
    }

    /// Black or white text, whichever is further from the colour's luminance.
    /// Only legibility of the engine's own badges, no contrast claim.
    func contrastingInk(_ v: SRGBValue) -> String {
        ColorDifference.relativeLuminance(v.color) > 0.4 ? "#000000" : "#FFFFFF"
    }

    func swatchLines(_ s: ResolvedSwatch, labels: [LabelField], roleLabel: String? = nil) -> [LabelLine] {
        var lines: [LabelLine] = []
        for field in labels {
            let value = field == .role ? (roleLabel ?? "") : s.text(field)
            let first = lines.isEmpty
            lines.append(LabelLine(text: value, bold: first, size: first ? Style.primarySize : Style.secondarySize,
                                   color: first ? Style.ink : Style.muted))
        }
        return lines
    }

    /// On a refined sheet, the values below the first line on one line, or at least the first two of them,
    /// when they fit there in every block.
    func compact(_ blocks: [[LabelLine]], width w: Double) -> [[LabelLine]] {
        guard Style.refined else { return blocks }
        let blocks = readable(blocks, width: w)
        guard blocks.contains(where: { $0.count > 2 && !$0[1].bold }) else { return blocks }
        func joined(_ limit: Int) -> [[LabelLine]] {
            blocks.map { lines in
                guard lines.count > 2, !lines[1].bold else { return lines }
                var second = lines[1]
                second.text = lines[1...].prefix(limit).map(\.text).filter { !$0.isEmpty }.joined(separator: " · ")
                return [lines[0], second] + lines[1...].dropFirst(limit)
            }
        }
        return [Int.max, 2].map(joined).first { all in
            all.allSatisfy { $0.count < 2 || $0[1].bold || Style.width(of: $0[1].text, size: $0[1].size, bold: $0[1].bold) <= w }
        } ?? blocks
    }

    /// Names that are too long for their column on two lines, and values in one smaller size when one would be cut.
    private func readable(_ blocks: [[LabelLine]], width w: Double) -> [[LabelLine]] {
        guard w > 0 else { return blocks }
        let widest = blocks.flatMap { $0.dropFirst() }.map { Style.width(of: $0.text, size: 1) }.max() ?? 0
        let valueSize = widest > 0 ? min(Style.secondarySize, max(9, (w / widest * 10).rounded(.down) / 10)) : Style.secondarySize
        let longestWord = blocks.compactMap(\.first).flatMap { $0.text.split(separator: " ") }.map { Style.width(of: String($0), size: 1, bold: true) }.max() ?? 0
        let nameSize = longestWord > 0 ? min(Style.primarySize, max(10, (w / longestWord * 10).rounded(.down) / 10)) : Style.primarySize
        return blocks.map { lines in
            guard var name = lines.first else { return lines }
            name.size = min(name.size, nameSize)
            var values = Array(lines.dropFirst())
            for i in values.indices { values[i].size = min(values[i].size, valueSize) }
            func fits(_ s: String) -> Bool { Style.width(of: s, size: name.size, bold: name.bold) <= w }
            guard !fits(name.text) else { return [name] + values }
            let words = name.text.split(separator: " ").map(String.init)
            guard words.count > 1 else { return [name] + values }
            // The first line takes the words that fit, at least one.
            var count = 1
            while count < words.count - 1, fits(words[...count].joined(separator: " ")) { count += 1 }
            var first = name, second = name
            first.text = words[..<count].joined(separator: " ")
            second.text = words[count...].joined(separator: " ")
            return [first, second] + values
        }
    }

    func metadata(_ s: ResolvedSwatch) -> [SceneGroup.Metadata] {
        var m = [SceneGroup.Metadata("swatch-id", s.swatch.id)]
        if let name = s.swatch.name { m.append(.init("name", name)) }
        switch s.appearance {
        case .color(let v): m.append(.init("hex", v.hex))
        case .preview(let v): m.append(.init("preview-hex", v.hex))
        case .unavailable: m.append(.init("resolution", "unavailable"))
        }
        if case .reference(let ref, _) = s.swatch.value {
            m.append(.init("catalog", "\(ref.namespace)@\(ref.edition)/\(ref.entryID)"))
        }
        return m
    }

    func describe(_ s: ResolvedSwatch) -> String {
        var parts = [s.text(.name), "(\(s.swatch.id))"]
        switch s.appearance {
        case .color(let v): parts.append(v.hex)
        case .preview(let v): parts.append("preview \(v.hex)")
        case .unavailable: parts.append("unavailable")
        }
        if case .reference(let ref, _) = s.swatch.value { parts.append("\(ref.namespace) \(ref.edition) \(ref.entryID)") }
        return parts.joined(separator: " ")
    }

    mutating func group(_ base: String, title: String?, metadata: [SceneGroup.Metadata], children: [SceneElement]) {
        elements.append(.group(SceneGroup(id: uniqueID(base), title: title, metadata: metadata, children: children)))
    }

    mutating func heading(_ s: String, y: Double, maxWidth: Double? = nil) -> SceneElement {
        text(s, x: left, baseline: y + Style.headingSize, size: Style.headingSize, bold: true, maxWidth: maxWidth ?? width)
    }

    // MARK: Swatch

    mutating func swatch(_ s: ResolvedSwatch, labels: [LabelField], shape: ChipShape) throws(ColorGraphicsError) {
        let lines = swatchLines(s, labels: labels)
        let labelH = Self.blockHeight(lines)
        var children: [SceneElement] = []
        switch shape {
        case .rectangle:
            let chipH = height - labelH - Style.gap
            guard chipH >= 24 else { throw overflow("the swatch with \(lines.count) labels") }
            chip(s, x: left, y: top, width: width, height: chipH, radius: Style.refined ? 14 : 8, into: &children)
            _ = labelBlock(lines, x: left, top: top + chipH + Style.gap, maxWidth: width, into: &children)
        case .square:
            let side = min(height, width * 0.5)
            guard side >= 24, labelH <= height else { throw overflow("the square swatch") }
            chip(s, x: left, y: top, width: side, height: side, radius: Style.refined ? 14 : 0, into: &children)
            _ = labelBlock(lines, x: left + side + 20, top: Style.refined ? top + (side - labelH) / 2 : top, maxWidth: width - side - 20, into: &children)
        }
        summary.append(describe(s))
        group("swatch-\(s.swatch.id)", title: describe(s), metadata: metadata(s), children: children)
    }

    // MARK: Palette

    mutating func paletteCell(_ s: ResolvedSwatch, index: Int, x: Double, y: Double, w: Double, chipH: Double, lines: [LabelLine]) {
        var children: [SceneElement] = []
        chip(s, x: x, y: y, width: w, height: chipH, into: &children)
        _ = labelBlock(lines, x: x, top: y + chipH + 8, maxWidth: w, into: &children)
        var meta = metadata(s)
        meta.insert(.init("position", String(index + 1)), at: 0)
        summary.append("\(index + 1). " + describe(s))
        group("swatch-\(index + 1)-\(s.swatch.id)", title: describe(s), metadata: meta, children: children)
    }

    mutating func palette(_ entries: [ResolvedSwatch], groups: [ResolvedGroup], style: PaletteLayout, labels: [LabelField]) throws(ColorGraphicsError) {
        let gap = Style.gap
        func blocks(_ list: [ResolvedSwatch], _ w: Double) -> [[LabelLine]] { compact(list.map { swatchLines($0, labels: labels) }, width: w) }
        func tallest(_ blocks: [[LabelLine]]) -> Double { blocks.map(Self.blockHeight).max() ?? 0 }
        switch style {
        case .strip:
            // A refined strip continues in a further row before its names get too small to read.
            let longest = entries.compactMap { swatchLines($0, labels: labels).first?.text }.flatMap { $0.split(separator: " ") }
                .map { Style.width(of: String($0), size: 11, bold: true) }.max() ?? 0
            var rows = 1, cols = entries.count
            func columnWidth() -> Double { (width - gap * Double(cols - 1)) / Double(cols) }
            while Style.refined, cols > 1, columnWidth() < longest { rows += 1; cols = (entries.count + rows - 1) / rows }
            let colW = columnWidth()
            let texts = blocks(entries, colW), labelH = tallest(texts)
            let chipH = Style.highest((height - gap * 1.5 * Double(rows - 1)) / Double(rows) - labelH - 8, width: colW)
            guard colW >= 40, chipH >= 24 else { throw overflow("a strip of \(entries.count) swatches") }
            for (i, s) in entries.enumerated() {
                paletteCell(s, index: i, x: left + Double(i % cols) * (colW + gap), y: top + Double(i / cols) * (chipH + 8 + labelH + gap * 1.5),
                            w: colW, chipH: chipH, lines: texts[i])
            }
        case .grid:
            let n = entries.count
            var cols = Int(Double(n).squareRoot().rounded(.up))
            cols = max(1, min(cols, Int((width + gap) / (120 + gap))))
            let rows = (n + cols - 1) / cols
            let colW = (width - gap * Double(cols - 1)) / Double(cols)
            let texts = blocks(entries, colW), labelH = tallest(texts)
            let chipH = Style.highest((height - gap * Double(rows - 1)) / Double(rows) - labelH - 8, width: colW * 0.7)
            let cellH = chipH + labelH + 8
            guard chipH >= 24 else { throw overflow("a grid of \(n) swatches") }
            for (i, s) in entries.enumerated() {
                paletteCell(s, index: i, x: left + Double(i % cols) * (colW + gap), y: top + Double(i / cols) * (cellH + gap),
                            w: colW, chipH: chipH, lines: texts[i])
            }
        case .groups:
            let headingH = Style.lineHeight(Style.headingSize) + 6
            let g = Double(groups.count)
            let sectionGap = gap * 1.5
            let maxN = Double(groups.map(\.entries.count).max() ?? 1)
            let colW = (width - gap * (maxN - 1)) / maxN
            let texts = blocks(groups.flatMap(\.entries), colW), labelH = tallest(texts)
            let chipH = Style.highest((height - sectionGap * (g - 1)) / g - headingH - labelH - 8, width: colW * 0.7)
            let groupH = chipH + headingH + labelH + 8
            guard colW >= 40, chipH >= 20 else { throw overflow("\(groups.count) palette groups") }
            var index = 0
            for (gi, grp) in groups.enumerated() {
                let y = top + Double(gi) * (groupH + sectionGap)
                elements.append(heading(grp.label, y: y))
                summary.append(grp.label + ":")
                for (j, s) in grp.entries.enumerated() {
                    paletteCell(s, index: index, x: left + Double(j) * (colW + gap), y: y + headingH, w: colW, chipH: chipH, lines: texts[index])
                    index += 1
                }
            }
        }
    }

    // MARK: Table

    static func header(_ c: TableColumn) -> String {
        switch c {
        case .id: "ID"
        case .name: "Name"
        case .swatch: "Swatch"
        case .hex: "Hex"
        case .rgb: "RGB"
        case .catalog: "Catalogue"
        case .entryID: "Entry"
        case .resolution: "Resolution"
        }
    }

    static func cell(_ s: ResolvedSwatch, _ c: TableColumn) -> String {
        switch c {
        case .id: s.text(.id)
        case .name: s.text(.name)
        case .swatch: ""
        case .hex: s.text(.hex)
        case .rgb: s.text(.rgb)
        case .catalog: s.text(.catalog)
        case .entryID: s.text(.entryID)
        case .resolution: s.text(.resolution)
        }
    }

    mutating func table(_ rows: [ResolvedSwatch], columns: [TableColumn], pageSize: Int?) throws(ColorGraphicsError) {
        let size = Style.refined ? 13.0 : 12, headerSize = Style.refined ? 12.0 : 11
        let pages: [[(Int, ResolvedSwatch)]] = {
            let numbered = Array(rows.enumerated())
            guard let pageSize else { return [numbered] }
            return stride(from: 0, to: numbered.count, by: pageSize).map { Array(numbered[$0..<min($0 + pageSize, numbered.count)]) }
        }()
        let captionH = pages.count > 1 ? 22.0 : 0
        let headerH = 26.0, pageGap = 18.0
        let fixed = Double(pages.count) * (captionH + headerH) + Double(pages.count - 1) * pageGap
        let rowH = min(36, (height - fixed) / Double(rows.count))
        guard rowH >= 20 else { throw overflow("a table of \(rows.count) rows") }

        // Column widths: natural text widths, scaled to the content width.
        let swatchW = 56.0, cellPad = 16.0
        var widths = columns.map { c -> Double in
            if c == .swatch { return swatchW }
            let texts = rows.map { Style.width(of: Self.cell($0, c), size: size) }
            return max(Style.width(of: Self.header(c), size: headerSize, bold: true), texts.max() ?? 0) + cellPad
        }
        let flexible = widths.enumerated().filter { columns[$0.offset] != .swatch }.map(\.element).reduce(0, +)
        let fixedW = widths.reduce(0, +) - flexible
        if flexible > 0 {
            let factor = (width - fixedW) / flexible
            // Shrink to fit, or share the spare width out in proportion.
            widths = widths.enumerated().map { columns[$0.offset] == .swatch ? $0.element : $0.element * factor }
        }
        var xs: [Double] = []
        var x = left
        for w in widths { xs.append(x); x += w }

        var y = top
        for (p, page) in pages.enumerated() {
            if pages.count > 1 {
                let first = page.first!.0 + 1, last = page.last!.0 + 1
                elements.append(text("Page \(p + 1) of \(pages.count) · rows \(first)–\(last)", x: left, baseline: y + 14,
                                     size: headerSize, bold: !Style.refined, color: Style.muted))
                y += captionH
            }
            for (i, c) in columns.enumerated() {
                elements.append(text(Self.header(c), x: xs[i], baseline: y + 17, size: headerSize,
                                     bold: !Style.refined, color: Style.muted, maxWidth: widths[i] - 8))
            }
            y += headerH
            elements.append(.line(SceneLine(x1: left, y1: y, x2: left + width, y2: y, stroke: Style.refined ? SceneStroke(color: Style.rule) : SceneStroke(color: Style.ink, opacity: 0.6, width: 1))))
            for (index, s) in page {
                var children: [SceneElement] = []
                for (i, c) in columns.enumerated() {
                    if c == .swatch {
                        chip(s, x: xs[i], y: y + 4, width: swatchW - 12, height: rowH - 8, radius: Style.refined ? 7 : 4, missingText: Style.refined ? "" : "N/A", into: &children)
                    } else {
                        children.append(text(Self.cell(s, c), x: xs[i], baseline: y + rowH / 2 + size * 0.35, size: size,
                                             maxWidth: widths[i] - 8, path: "/input/swatches/\(index)"))
                    }
                }
                y += rowH
                if !Style.refined || index != page.last!.0 {
                    children.append(.line(SceneLine(x1: left, y1: y, x2: left + width, y2: y, stroke: SceneStroke(color: Style.rule))))
                }
                var meta = metadata(s)
                meta.insert(.init("row", String(index + 1)), at: 0)
                summary.append("\(index + 1). " + describe(s))
                group("row-\(index + 1)-\(s.swatch.id)", title: describe(s), metadata: meta, children: children)
            }
            y += pageGap
        }
    }

    // MARK: Roles

    func roleState(_ r: ResolvedRole) -> String {
        switch r.state {
        case .assigned(_, let path) where !path.isEmpty: "alias of " + path.joined(separator: " → ")
        case .assigned: ""
        case .missing: r.definition.required ? "Missing · required role" : "Not assigned · optional role"
        }
    }

    func roleLines(_ r: ResolvedRole, labels: [LabelField], stateLine: Bool) -> [LabelLine] {
        if Style.refined, r.swatch == nil {
            return [LabelLine(text: r.definition.label, bold: true, size: Style.primarySize, color: Style.ink),
                    LabelLine(text: r.definition.required ? "Missing" : "Not assigned", bold: false, size: Style.secondarySize, color: Style.muted)]
        }
        var lines: [LabelLine] = []
        for field in labels {
            let first = lines.isEmpty
            let value: String
            switch (field, r.swatch) {
            case (.role, _): value = r.definition.label + (r.definition.required ? "" : " (optional)")
            case (_, let s?): value = s.text(field)
            case (.name, nil): value = roleState(r)
            case (_, nil): value = "no binding"
            }
            lines.append(LabelLine(text: value, bold: first, size: first ? Style.primarySize : Style.secondarySize,
                                   color: first ? Style.ink : Style.muted))
        }
        if stateLine {
            lines.append(LabelLine(text: r.swatch == nil ? "" : roleState(r), bold: false, size: Style.secondarySize, color: Style.muted))
        }
        return lines
    }

    func roleMetadata(_ r: ResolvedRole, mode: String) -> [SceneGroup.Metadata] {
        var m: [SceneGroup.Metadata] = [.init("role", r.definition.id), .init("mode", mode),
                                        .init("required", r.definition.required ? "true" : "false")]
        switch r.state {
        case .assigned(let s, let path):
            if !path.isEmpty { m.append(.init("alias-path", path.joined(separator: " "))) }
            m += metadata(s)
        case .missing: m.append(.init("state", "missing"))
        }
        return m
    }

    func describe(_ r: ResolvedRole) -> String {
        let state = roleState(r)
        let value = r.swatch.map(describe) ?? ""
        return [r.definition.label, value, state].filter { !$0.isEmpty }.joined(separator: " ")
    }

    mutating func roleBoard(modeID: String, groups: [ResolvedRoleGroup], pairs: [ResolvedPair], labels: [LabelField]) throws(ColorGraphicsError) {
        let gap = Style.gap, minCard = 150.0
        let cols = max(1, Int((width + gap) / (minCard + gap)))
        let cardW = (width - gap * Double(cols - 1)) / Double(cols)
        let allRoles = groups.flatMap(\.roles)
        let stateLine = allRoles.contains { if case .assigned(_, let path) = $0.state { !path.isEmpty } else { false } }
        let texts = compact(allRoles.map { roleLines($0, labels: labels, stateLine: stateLine) }, width: cardW)
        let textH = texts.map(Self.blockHeight).max() ?? 0
        let headingH = Style.lineHeight(Style.headingSize) + 6
        let sectionGap = Style.refined ? 18.0 : 12
        let cardRows = groups.map { Double(($0.roles.count + cols - 1) / cols) }
        let rowCount = cardRows.reduce(0, +)
        let tileH = 40.0
        let pairRows = pairs.isEmpty ? 0 : Double((pairs.count + cols - 1) / cols)
        let pairCaptionH = Style.refined ? 0 : Style.lineHeight(Style.secondarySize) + 6
        let pairBlock = pairs.isEmpty ? 0 : sectionGap + headingH + pairRows * (tileH + pairCaptionH) + (pairRows - 1) * gap
            + (Style.showsNotes ? Style.lineHeight(10) + 4 : 0)
        let fixed = Double(groups.count) * headingH + Double(groups.count - 1) * sectionGap
            + rowCount * (textH + 8) + (rowCount - Double(groups.count)) * gap + pairBlock
        let chipH = min(80, (height - fixed) / rowCount)
        guard chipH >= 24 else { throw overflow("\(allRoles.count) roles in \(groups.count) groups") }

        var y = top, roleIndex = 0
        for (gi, grp) in groups.enumerated() {
            if gi > 0 { y += sectionGap }
            elements.append(heading(grp.label, y: y))
            summary.append(grp.label + ":")
            y += headingH
            for (i, r) in grp.roles.enumerated() {
                let x = left + Double(i % cols) * (cardW + gap)
                let cy = y + Double(i / cols) * (chipH + 8 + textH + gap)
                var children: [SceneElement] = []
                chip(r.swatch, x: x, y: cy, width: cardW, height: chipH,
                     missingText: Style.refined && r.swatch == nil ? "" : r.swatch == nil ? (r.definition.required ? "MISSING" : "NOT ASSIGNED") : "UNAVAILABLE", into: &children)
                _ = labelBlock(texts[roleIndex], x: x, top: cy + chipH + 8, maxWidth: cardW, into: &children)
                roleIndex += 1
                summary.append(describe(r))
                group("role-\(r.definition.id)", title: describe(r), metadata: roleMetadata(r, mode: modeID), children: children)
            }
            let rows = Double((grp.roles.count + cols - 1) / cols)
            y += rows * (chipH + 8 + textH) + (rows - 1) * gap
        }
        guard !pairs.isEmpty else { return }
        y += sectionGap
        elements.append(heading(Style.refined ? "Text on background" : "Foreground / background pairs", y: y))
        summary.append("Pairs:")
        y += headingH
        for (i, p) in pairs.enumerated() {
            let x = left + Double(i % cols) * (cardW + gap)
            let ty = y + Double(i / cols) * (tileH + pairCaptionH + gap)
            var children: [SceneElement] = []
            chip(p.background.swatch, x: x, y: ty, width: cardW, height: tileH,
                 missingText: "NO BACKGROUND", into: &children)
            if let fg = p.foreground.swatch?.appearance.value, p.background.swatch?.appearance.value != nil {
                children.append(text("Aa", x: x + 12, baseline: ty + tileH / 2 + 6.5, size: 18, bold: true, color: fg.hex))
                let label = p.foreground.definition.label
                let fitting = Style.refined ? min(12, max(9, ((cardW - 56) / Style.width(of: label, size: 1) * 10).rounded(.down) / 10)) : 12
                children.append(text(label, x: x + 44, baseline: ty + tileH / 2 + 4.5, size: fitting,
                                     color: fg.hex, maxWidth: cardW - 56))
            } else if p.background.swatch?.appearance.value != nil {
                children.append(text("no foreground", x: x + 12, baseline: ty + tileH / 2 + 4, size: 11, bold: !Style.refined,
                                     color: contrastingInk(p.background.swatch!.appearance.value!), maxWidth: cardW - 24))
            }
            let caption = [LabelLine(text: "\(p.foreground.definition.label) on \(p.background.definition.label)", bold: false,
                                     size: Style.secondarySize, color: Style.muted)]
            if !Style.refined { _ = labelBlock(caption, x: x, top: ty + tileH + 6, maxWidth: cardW, into: &children) }
            let title = "\(p.foreground.definition.label) on \(p.background.definition.label)"
            summary.append(title)
            var meta: [SceneGroup.Metadata] = [.init("foreground-role", p.pair.foreground), .init("background-role", p.pair.background)]
            if let f = p.foreground.swatch?.appearance.value { meta.append(.init("foreground-hex", f.hex)) }
            if let b = p.background.swatch?.appearance.value { meta.append(.init("background-hex", b.hex)) }
            group("pair-\(p.pair.foreground)-on-\(p.pair.background)", title: title, metadata: meta, children: children)
        }
        guard Style.showsNotes else {
            summary.append("Pair previews show assignments only; they are not contrast or accessibility assessments.")
            return
        }
        let noteY = y + pairRows * (tileH + pairCaptionH) + (pairRows - 1) * gap + 4
        elements.append(text("Pair previews show assignments only; they are not contrast or accessibility assessments.",
                             x: left, baseline: noteY + 10, size: 10, color: Style.muted, maxWidth: width))
    }

    mutating func themeMatrix(schema: RoleSchema, modes: [ResolvedMode], labels: [LabelField]) throws(ColorGraphicsError) {
        let headerH = 30.0
        let roleSize = 12.5
        let showRole = labels.contains(.role)
        let cellLabels = labels.filter { $0 != .role }
        let roleColW = min(width * 0.3, (schema.roles.map {
            max(Style.width(of: $0.label, size: roleSize, bold: true),
                Style.width(of: ($0.group ?? "") + ($0.required ? "" : " · optional"), size: Style.secondarySize))
        }.max() ?? 0) + 20)
        let roleCol = showRole ? roleColW : 0
        let m = Double(modes.count)
        let colGap = 14.0
        let colW = (width - roleCol - colGap * (m - 1)) / m
        let rowH = min(64, (height - headerH) / Double(schema.roles.count))
        guard rowH >= 28, colW >= 90 else { throw overflow("a matrix of \(schema.roles.count) roles × \(modes.count) modes") }
        let chipW = min(56, colW * 0.32)

        for (j, mode) in modes.enumerated() {
            let x = left + roleCol + Double(j) * (colW + colGap)
            elements.append(text(mode.mode.id, x: x, baseline: top + 18, size: Style.headingSize, bold: true, maxWidth: colW))
        }
        elements.append(.line(SceneLine(x1: left, y1: top + headerH - 4, x2: left + width, y2: top + headerH - 4,
                                        stroke: Style.refined ? SceneStroke(color: Style.rule) : SceneStroke(color: Style.ink, opacity: 0.6))))
        for (i, role) in schema.roles.enumerated() {
            let y = top + headerH + Double(i) * rowH
            if showRole {
                elements.append(text(role.label, x: left, baseline: y + rowH / 2 - 1, size: roleSize, bold: true, maxWidth: roleCol - 12))
                let sub = (role.group ?? "") + (role.required ? "" : " · optional")
                if !sub.isEmpty {
                    elements.append(text(sub, x: left, baseline: y + rowH / 2 + 13, size: Style.secondarySize, color: Style.muted, maxWidth: roleCol - 12))
                }
            }
            for (j, mode) in modes.enumerated() {
                let r = mode.roles[i]
                let x = left + roleCol + Double(j) * (colW + colGap)
                var children: [SceneElement] = []
                chip(r.swatch, x: x, y: y + 5, width: chipW, height: rowH - 10, radius: Style.refined ? 8 : 4, missingText: Style.refined ? "" : "—", into: &children)
                var lines: [LabelLine] = []
                for field in cellLabels {
                    let value: String = r.swatch.map { $0.text(field) } ?? (lines.isEmpty ? (r.definition.required ? "Missing" : "Not assigned") : "no binding")
                    let first = lines.isEmpty
                    lines.append(LabelLine(text: value, bold: first, size: first ? 12 : Style.secondarySize, color: first ? Style.ink : Style.muted))
                }
                let state = roleState(r)
                if Style.refined, r.swatch == nil {
                    lines = [LabelLine(text: r.definition.required ? "Missing" : "Not assigned", bold: false, size: 12, color: Style.muted)]
                } else if !state.isEmpty, r.swatch != nil { lines.append(LabelLine(text: state, bold: false, size: Style.secondarySize, color: Style.muted)) }
                if r.swatch == nil, !Style.refined { lines.append(LabelLine(text: r.definition.required ? "required role" : "optional role", bold: false, size: Style.secondarySize, color: Style.muted)) }
                while Self.blockHeight(lines) > rowH - 6, lines.count > 1 {
                    let dropped = lines.removeLast()
                    diagnostics.append(ColorDiagnostic(.note, .labelTruncated, at: "/roleModes/\(mode.mode.id)/bindings/\(role.id)",
                                                       "label \"\(dropped.text)\" dropped: the row is \(fmt(rowH)) high"))
                }
                let textH = Self.blockHeight(lines)
                _ = labelBlock(lines, x: x + chipW + 10, top: y + (rowH - textH) / 2, maxWidth: colW - chipW - 10, into: &children)
                summary.append("\(mode.mode.id): " + describe(r))
                group("cell-\(mode.mode.id)-\(role.id)", title: "\(mode.mode.id): " + describe(r),
                      metadata: roleMetadata(r, mode: mode.mode.id), children: children)
            }
            if !Style.refined || i < schema.roles.count - 1 {
                elements.append(.line(SceneLine(x1: left, y1: y + rowH, x2: left + width, y2: y + rowH, stroke: SceneStroke(color: Style.rule))))
            }
        }
    }
}

/// A number for text: at most two decimals, no trailing zeros.
func fmt(_ v: Double) -> String {
    let r = (v * 100).rounded() / 100
    if r == r.rounded() { return String(Int(r)) }
    var s = String(r)
    while s.hasSuffix("0") { s.removeLast() }
    return s
}
