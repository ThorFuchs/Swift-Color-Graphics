// SPDX-License-Identifier: Apache-2.0
import ColorKit

extension ColorResolver {
    /// Relative tolerance of the proportion sum check.
    static let shareTolerance = 1e-9

    static func resolvePath(_ request: ColorRequest, in context: ColorContext, notes: inout [ColorDiagnostic]) throws(ColorGraphicsError) -> ColorSpec.Content {
        switch (request.input, request.parameters) {
        case (.colorProportion(let p), .proportionStrip(let orientation, let labels, let showResidual)):
            return try proportion(p, orientation: orientation, labels: labels, showResidual: showResidual, in: context, notes: &notes)

        case (.gradient(let g), .gradientBar(let orientation, let showStops, let ticks)):
            return .gradientBar(try gradient(g, in: context, notes: &notes), orientation: orientation, showStops: showStops, ticks: ticks)

        case (.gradient(let g), .gradientSamples(let count, let rule, let labels, let orientation)):
            let path = try gradient(g, in: context, notes: &notes)
            let positions: [Double] = switch rule {
            case .uniformEndpoints: (0..<count).map { Double($0) / Double(count - 1) }
            case .explicit(let p): p
            }
            var samples: [GradientSample] = []
            for t in positions { samples.append(GradientSample(position: t, value: try path.value(at: t))) }
            return .gradientSamples(path, samples: samples, labels: labels, orientation: orientation)

        case (.grid(let g), .grid(let labels)):
            return try grid(g, labels: labels, in: context, notes: &notes)

        case (.toneScale(let t), .toneScale(let orientation, let labels)):
            guard !t.steps.isEmpty else { throw ColorGraphicsError(.invalidValue, at: "/input/steps", "a tone scale needs at least one step") }
            var steps: [ResolvedToneStep] = []
            for (i, step) in t.steps.enumerated() {
                let path = "/input/steps/\(i)"
                guard step.index.isFinite else { throw ColorGraphicsError(.invalidValue, at: "\(path)/index", "index must be finite") }
                if let last = steps.last, step.index <= last.index {
                    throw ColorGraphicsError(.invalidValue, at: "\(path)/index", "tone keys must be unique and increasing; colours are never sorted")
                }
                steps.append(ResolvedToneStep(index: step.index, swatch: try swatch(step.swatch, in: context, at: "\(path)/swatch", notes: &notes)))
            }
            return .toneScale(family: t.family, indexMeaning: t.indexMeaning, steps: steps, orientation: orientation, labels: labels)

        case (.hueWheel(let w), .hueWheel(let radial, let neutral, let guide, let labels)):
            var entries: [HueEntry] = []
            for (i, id) in w.swatches.enumerated() {
                let path = "/input/swatches/\(i)"
                guard !w.swatches[..<i].contains(id) else { throw ColorGraphicsError(.duplicateID, at: path, "\"\(id)\" is listed twice") }
                let s = try swatch(id, in: context, at: path, notes: &notes)
                guard let v = s.appearance.value else {
                    throw ColorGraphicsError(.unavailablePreview, at: path, "\"\(id)\" has no colour and no hue coordinate")
                }
                entries.append(HueEntry(swatch: s, hsl: HSLCoordinates(encodedSRGB: v.components)))
            }
            for (i, r) in w.relations.enumerated() {
                for (side, id) in [("from", r.from), ("to", r.to)] where !w.swatches.contains(id) {
                    throw ColorGraphicsError(.unknownSwatch, at: "/input/relations/\(i)/\(side)", "\"\(id)\" is not on the wheel")
                }
                if r.from == r.to { throw ColorGraphicsError(.invalidValue, at: "/input/relations/\(i)", "a relation joins two different swatches") }
            }
            let neutrals = entries.filter { $0.hsl.hue == nil }.map(\.swatch.swatch.id)
            if !neutrals.isEmpty {
                notes.append(ColorDiagnostic(.note, .achromaticHue, at: "/input/swatches",
                                             "achromatic (no hue): \(neutrals.joined(separator: ", ")); placed by neutralPolicy \(neutral.rawValue)"))
            }
            return .hueWheel(entries: entries, relations: w.relations, radial: radial, neutral: neutral, hueGuide: guide, labels: labels)

        case (.hueSpectrum(let h), .hueSpectrum(let layout, let labels, let guide)):
            return try hueSpectrum(h, layout: layout, labels: labels, showGuide: guide)

        case (.imagePalette(let input), .imagePalette(let layout, let aspect, let labels, let showPopulation)):
            guard let image = context.image(input.imageID) else {
                throw ColorGraphicsError(.unknownImage, at: "/input/imageID", "image \"\(input.imageID)\" is not bound in the context")
            }
            let result = try PaletteExtractor.extract(image, input.extraction)
            if input.extraction.algorithm == .medianCutRGB8 {
                notes.append(ColorDiagnostic(.note, .clusterPopulation, at: "/input/extraction/algorithm",
                                             "median-cut representatives are synthesised means; counts are cluster populations, not pixels of that exact colour"))
            }
            return .imagePalette(image: image, result: result, layout: layout, aspect: aspect, labels: labels, showPopulation: showPopulation)

        case (.visionPreview(let v), .visionPreview(let layout, let labels, let showMode)):
            guard !v.swatches.isEmpty, v.swatches.count <= 16 else { throw ColorGraphicsError(.limitExceeded, at: "/input/swatches", "1 to 16 swatches") }
            guard !v.modes.isEmpty else { throw ColorGraphicsError(.invalidValue, at: "/input/modes", "at least one mode") }
            for (i, m) in v.modes.enumerated() where v.modes[..<i].contains(m) {
                throw ColorGraphicsError(.duplicateID, at: "/input/modes/\(i)", "mode \(m.label) \(m.severityText ?? "") is listed twice")
            }
            for (i, id) in v.swatches.enumerated() where v.swatches[..<i].contains(id) {
                throw ColorGraphicsError(.duplicateID, at: "/input/swatches/\(i)", "\"\(id)\" is listed twice")
            }
            let swatches = try swatches(v.swatches, in: context, at: "/input/swatches", notes: &notes)
            var cells: [[VisionCell]] = []
            var clipped: [String] = []
            var unsimulated: [String] = []
            for mode in v.modes {
                var row: [VisionCell] = []
                for s in swatches {
                    guard case .color(let value) = s.appearance else {
                        row.append(VisionCell(swatch: s, mode: mode, value: nil, excursion: 0))
                        if !unsimulated.contains(s.swatch.id) { unsimulated.append(s.swatch.id) }
                        continue
                    }
                    switch mode {
                    case .original:
                        row.append(VisionCell(swatch: s, mode: mode, value: value, excursion: 0))
                    case .simulated(let d, let severity):
                        let r = try MachadoModel.simulate(value, d, severity: severity)
                        if r.excursion > 1e-9 { clipped.append("\(s.swatch.id) \(d.rawValue) \(formatNumber(severity, digits: 1)) by \(formatNumber(r.excursion, digits: 4))") }
                        row.append(VisionCell(swatch: s, mode: mode, value: r.value, excursion: r.excursion))
                    }
                }
                cells.append(row)
            }
            if !clipped.isEmpty {
                notes.append(ColorDiagnostic(.note, .outOfGamut, at: "/input/modes",
                                             "simulated values clipped to the sRGB cube in linear light: " + clipped.joined(separator: "; ")))
            }
            if !unsimulated.isEmpty {
                notes.append(ColorDiagnostic(.note, .unavailablePreview, at: "/input/swatches",
                                             "not simulated (no literal colour): " + unsimulated.joined(separator: ", ")))
            }
            return .visionPreview(cells: cells, layout: layout, labels: labels, showMode: showMode)

        case (.contrastMatrix(let m), .contrastMatrix(let layout, let labels, let showCriterion)):
            guard !m.foregrounds.isEmpty, !m.backgrounds.isEmpty else {
                throw ColorGraphicsError(.invalidValue, at: "/input", "at least one foreground and one background")
            }
            guard m.foregrounds.count * m.backgrounds.count <= 64 else {
                throw ColorGraphicsError(.limitExceeded, at: "/input", "at most 64 pairs")
            }
            if layout == .pairCards, m.foregrounds.count * m.backgrounds.count > 12 {
                throw ColorGraphicsError(.limitExceeded, at: "/parameters/layout", "pairCards shows at most 12 pairs; use matrix")
            }
            if showCriterion, m.criterion == nil {
                throw ColorGraphicsError(.invalidValue, at: "/parameters/showCriterion", "no criterion to show; the input criterion is none")
            }
            for (name, ids) in [("foregrounds", m.foregrounds), ("backgrounds", m.backgrounds)] {
                for (i, id) in ids.enumerated() where ids[..<i].contains(id) {
                    throw ColorGraphicsError(.duplicateID, at: "/input/\(name)/\(i)", "\"\(id)\" is listed twice")
                }
            }
            let fgs = try swatches(m.foregrounds, in: context, at: "/input/foregrounds", notes: &notes)
            let bgs = try swatches(m.backgrounds, in: context, at: "/input/backgrounds", notes: &notes)
            var withoutRatio: [String] = []
            for s in fgs + bgs {
                if case .color = s.appearance { continue }
                if !withoutRatio.contains(s.swatch.id) { withoutRatio.append(s.swatch.id) }
            }
            if !withoutRatio.isEmpty {
                notes.append(ColorDiagnostic(.note, .noContrastRatio, at: "/input",
                                             "no ratio for \(withoutRatio.joined(separator: ", ")): only literal opaque colours are measured, never previews"))
            }
            let pairs = fgs.map { fg in
                bgs.map { bg -> ContrastPair in
                    guard case .color(let f) = fg.appearance, case .color(let b) = bg.appearance else {
                        return ContrastPair(foreground: fg, background: bg, ratio: nil, meetsCriterion: nil)
                    }
                    let ratio = ContrastMetric.ratio(f, b)
                    return ContrastPair(foreground: fg, background: bg, ratio: ratio, meetsCriterion: m.criterion?.isMet(by: ratio))
                }
            }
            return .contrastMatrix(pairs: pairs, criterion: m.criterion, layout: layout, labels: labels, showCriterion: showCriterion)

        default:
            throw ColorGraphicsError(.invalidValue, at: "/parameters", "parameters do not belong to \(request.profile.rawValue)")
        }
    }

    static func gradient(_ g: GradientInput, in context: ColorContext, notes: inout [ColorDiagnostic]) throws(ColorGraphicsError) -> ResolvedGradient {
        guard g.stops.count >= 2 else { throw ColorGraphicsError(.invalidValue, at: "/input/stops", "a gradient needs at least two stops") }
        guard g.stops.first!.position == 0, g.stops.last!.position == 1 else {
            throw ColorGraphicsError(.invalidValue, at: "/input/stops", "the first stop is at 0 and the last at 1")
        }
        var stops: [ResolvedGradient.Stop] = []
        for (i, s) in g.stops.enumerated() {
            let path = "/input/stops/\(i)"
            if let last = stops.last, s.position <= last.position {
                throw ColorGraphicsError(.invalidValue, at: "\(path)/position", "stop positions must be strictly increasing")
            }
            let resolved = try swatch(s.swatch, in: context, at: "\(path)/swatch", notes: &notes)
            guard case .color = resolved.appearance else {
                throw ColorGraphicsError(.unavailablePreview, at: "\(path)/swatch", "a gradient stop needs a literal colour; \"\(s.swatch)\" has none")
            }
            stops.append(ResolvedGradient.Stop(position: s.position, swatch: resolved))
        }
        let interpolation: ColorGradient.Interpolation = g.interpolation == .srgbEncoded ? .srgb : .linearSRGB
        let path: ColorGradient
        do {
            path = try ColorGradient(stops: stops.map { ColorGradient.Stop($0.value.color, at: $0.position) }, interpolation: interpolation)
        } catch {
            throw ColorGraphicsError(.invalidValue, at: "/input/stops", "invalid gradient: \(error)")
        }
        return ResolvedGradient(interpolation: g.interpolation, stops: stops, path: path)
    }

    static func grid(_ g: GridInput, labels: [LabelField], in context: ColorContext, notes: inout [ColorDiagnostic]) throws(ColorGraphicsError) -> ColorSpec.Content {
        guard let columns = g.cells.first?.count, columns > 0 else { throw ColorGraphicsError(.invalidValue, at: "/input/cells", "a grid needs at least one cell") }
        for (i, row) in g.cells.enumerated() where row.count != columns {
            throw ColorGraphicsError(.invalidValue, at: "/input/cells/\(i)", "row \(i) has \(row.count) cells, row 0 has \(columns); grids are rectangular")
        }
        guard g.rowKeys.count == g.cells.count else {
            throw ColorGraphicsError(.invalidValue, at: "/input/rowKeys", "\(g.rowKeys.count) row keys for \(g.cells.count) rows")
        }
        guard g.columnKeys.count == columns else {
            throw ColorGraphicsError(.invalidValue, at: "/input/columnKeys", "\(g.columnKeys.count) column keys for \(columns) columns")
        }
        for (name, keys) in [("rowKeys", g.rowKeys), ("columnKeys", g.columnKeys)] where Set(keys).count != keys.count {
            throw ColorGraphicsError(.duplicateID, at: "/input/\(name)", "keys must be unique")
        }
        var cells: [[ResolvedSwatch?]] = []
        for (i, row) in g.cells.enumerated() {
            var resolved: [ResolvedSwatch?] = []
            for (j, id) in row.enumerated() {
                if let id {
                    resolved.append(try swatch(id, in: context, at: "/input/cells/\(i)/\(j)", notes: &notes))
                } else {
                    resolved.append(nil)
                    notes.append(ColorDiagnostic(.note, .missingCell, at: "/input/cells/\(i)/\(j)",
                                                 "cell \(g.rowKeys[i])/\(g.columnKeys[j]) is explicitly missing"))
                }
            }
            cells.append(resolved)
        }
        return .grid(cells: cells, rowKeys: g.rowKeys, columnKeys: g.columnKeys, labels: labels)
    }

    static func proportion(_ p: ProportionInput, orientation: Orientation, labels: [LabelField], showResidual: Bool,
                           in context: ColorContext, notes: inout [ColorDiagnostic]) throws(ColorGraphicsError) -> ColorSpec.Content {
        guard p.denominator.isFinite, p.denominator > 0 else {
            throw ColorGraphicsError(.invalidValue, at: "/input/denominator", "the denominator must be finite and positive")
        }
        guard p.residual.isFinite, p.residual >= 0 else {
            throw ColorGraphicsError(.invalidValue, at: "/input/residual", "the residual must be finite and non-negative")
        }
        guard !p.entries.isEmpty else { throw ColorGraphicsError(.invalidValue, at: "/input/entries", "at least one entry") }
        var shares: [ResolvedShare] = []
        var sum = p.residual
        for (i, e) in p.entries.enumerated() {
            let path = "/input/entries/\(i)"
            guard e.weight.isFinite, e.weight >= 0 else { throw ColorGraphicsError(.invalidValue, at: "\(path)/weight", "weights are finite and non-negative") }
            guard !p.entries[..<i].contains(where: { $0.swatch == e.swatch }) else {
                throw ColorGraphicsError(.duplicateID, at: "\(path)/swatch", "\"\(e.swatch)\" has two entries")
            }
            shares.append(ResolvedShare(swatch: try swatch(e.swatch, in: context, at: "\(path)/swatch", notes: &notes), weight: e.weight))
            sum += e.weight
        }
        guard abs(sum - p.denominator) <= shareTolerance * p.denominator else {
            throw ColorGraphicsError(.invalidValue, at: "/input/denominator",
                                     "entries plus residual are \(formatNumber(sum, digits: 9)), the denominator is \(formatNumber(p.denominator, digits: 9)); shares are never renormalised")
        }
        if p.residual > 0, !showResidual {
            throw ColorGraphicsError(.invalidValue, at: "/parameters/showResidual",
                                     "hiding a residual of \(formatNumber(p.residual)) would make the shown shares look complete")
        }
        if case .imagePopulation(let population) = p.basis {
            try verify(population, p, shares: shares, in: context, notes: &notes)
        }
        return .proportionStrip(basis: p.basis, denominator: p.denominator, shares: shares, residual: p.residual,
                                orientation: orientation, labels: labels)
    }

    /// Re-runs an exact histogram basis against the bound image: every
    /// weight must be the exact frequency of its swatch's RGB8 value, the
    /// denominator the eligible population and the residual the rest.
    static func verify(_ population: ImagePopulation, _ p: ProportionInput, shares: [ResolvedShare],
                       in context: ColorContext, notes: inout [ColorDiagnostic]) throws(ColorGraphicsError) {
        guard let image = context.image(population.imageID) else {
            notes.append(ColorDiagnostic(.note, .unverifiedPopulation, at: "/input/basis/imageID",
                                         "image \(population.imageID) is not bound; shares are drawn as supplied, not re-counted"))
            return
        }
        guard population.algorithm == PaletteAlgorithm.histogramRGB8.rawValue, population.algorithmVersion == PaletteExtraction.admittedVersion,
              population.sampling == "allPixels", population.workingSpace == "srgb" else {
            notes.append(ColorDiagnostic(.note, .unverifiedPopulation, at: "/input/basis",
                                         "only histogramRGB8 \(PaletteExtraction.admittedVersion) over all pixels in srgb is re-counted; shares are drawn as supplied"))
            return
        }
        let h = try PaletteExtractor.histogram(image, region: population.pixelRegion, minimumAlpha: population.minimumAlpha)
        let counts = Dictionary(uniqueKeysWithValues: h.entries.map { ($0.rgb, $0.count) })
        let eligible = h.entries.reduce(0) { $0 + $1.count }
        guard p.denominator == Double(eligible) else {
            throw ColorGraphicsError(.populationMismatch, at: "/input/denominator",
                                     "image \(image.id) has \(eligible) eligible pixels in \(h.region.text); the denominator is \(formatNumber(p.denominator))")
        }
        for (i, share) in shares.enumerated() {
            guard case .color(let v) = share.swatch.appearance else {
                throw ColorGraphicsError(.populationMismatch, at: "/input/entries/\(i)/swatch",
                                         "\"\(share.swatch.swatch.id)\" has no literal colour to count in the image")
            }
            let key = RGB8(v.bytes[0], v.bytes[1], v.bytes[2])
            let found = counts[key] ?? 0
            guard Double(found) == share.weight else {
                throw ColorGraphicsError(.populationMismatch, at: "/input/entries/\(i)/weight",
                                         "\(key.hex) occurs \(found) times in \(image.id), the weight is \(formatNumber(share.weight))")
            }
        }
        let shown = shares.reduce(0.0) { $0 + $1.weight }
        guard p.residual == Double(eligible) - shown else {
            throw ColorGraphicsError(.populationMismatch, at: "/input/residual",
                                     "the rest of the eligible pixels is \(formatNumber(Double(eligible) - shown)), the residual is \(formatNumber(p.residual))")
        }
    }

    static func hueSpectrum(_ h: HueSpectrumInput, layout: SpectrumLayout, labels: [LabelField], showGuide: Bool) throws(ColorGraphicsError) -> ColorSpec.Content {
        guard h.startHue.isFinite, h.startHue >= 0, h.startHue < 360 else {
            throw ColorGraphicsError(.invalidValue, at: "/input/startHue", "startHue is in [0, 360)")
        }
        guard h.spanDegrees.isFinite, h.spanDegrees != 0, abs(h.spanDegrees) <= 360 else {
            throw ColorGraphicsError(.invalidValue, at: "/input/spanDegrees", "the span is non-zero and at most 360° either way")
        }
        guard h.saturation > 0, h.lightness > 0, h.lightness < 1 else {
            throw ColorGraphicsError(.invalidValue, at: "/input", "hue is powerless at saturation 0 or lightness 0 or 1; every sample would be the same colour")
        }
        var samples: [HueSample] = []
        switch h.sampling {
        case .discrete(let count, let end):
            if h.isFullTurn, end == .includeBoth {
                throw ColorGraphicsError(.invalidValue, at: "/input/sampling/endPolicy", "a full turn with includeBoth repeats the seam colour; use excludeFinal")
            }
            let divisor = Double(end == .includeBoth ? count - 1 : count)
            for i in 0..<count {
                let t = Double(i) / divisor
                samples.append(try hueSample(h, t: t))
            }
        case .continuous:
            if layout == .swatchStrip {
                throw ColorGraphicsError(.invalidValue, at: "/parameters/layout", "a continuous interval is drawn as ring or rainbowArc")
            }
        }
        if layout == .ring, !h.isFullTurn, case .continuous = h.sampling {
            throw ColorGraphicsError(.invalidValue, at: "/parameters/layout", "a continuous ring needs a full turn; use rainbowArc for a partial interval")
        }
        return .hueSpectrum(h, samples: samples, layout: layout, labels: labels, showGuide: showGuide)
    }

    /// The colour at parameter `t` of a hue interval.
    public static func hueSample(_ h: HueSpectrumInput, t: Double) throws(ColorGraphicsError) -> HueSample {
        let hue = h.startHue + h.spanDegrees * t
        let c = HSLCoordinates.encodedSRGB(hue: hue, saturation: h.saturation, lightness: h.lightness)
        return HueSample(hue: hue, t: t, value: SRGBCodec.value(color: try SRGBCodec.color(components: c), components: c))
    }
}
