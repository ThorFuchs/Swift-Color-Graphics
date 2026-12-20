// SPDX-License-Identifier: Apache-2.0
import ColorGraphics
import ColorGraphicsCore
import ColorGraphicsSVG
import Foundation
import Testing

// CG03B/CG03C gates: exact histogram counts and ties, alpha exclusion,
// region bounds, the pinned median cut, population re-counting, and
// contrast ratios against independent vectors.

func palette(_ id: String) throws -> PaletteExtractionResult {
    guard case .imagePalette(_, let result, _, _, _, _) = try spec(id).content else { throw CancellationError() }
    return result
}

func hexes(_ r: PaletteExtractionResult) -> [String] { r.colors.map { "\($0.rgb.hex) \($0.count)" } }

func image(_ rows: [[RGBA8]]) throws -> BoundImage {
    try BoundImage(id: "t", width: rows[0].count, height: rows.count, pixels: rows.flatMap { $0 })
}

let paletteInput = #"{"kind": "imagePalette", "imageID": "four-blocks", "extraction": {"algorithm": "histogramRGB8", "algorithmVersion": "candidate-1", "maxColors": 4, "workingSpace": "srgb", "region": REGION, "alphaPolicy": {"kind": "excludeTransparent", "minimumAlpha": 255}, "sampling": {"kind": "allPixels"}}}"#

@Suite struct ImagePalette {
    @Test func exactHistogramWithTiesByRGB() throws {
        let r = try palette("image-palette.simple")
        #expect(r.eligibleCount == 24 && r.excludedCount == 0 && r.residualCount == 0)
        // A3B29A and FAFAF5 tie at 6: RGB ascending.
        #expect(hexes(r) == ["#1F5287 8", "#A3B29A 6", "#FAFAF5 6", "#C17B60 4"])
    }

    @Test func transparentPixelsAreExcludedAndTheRestIsResidual() throws {
        let r = try palette("image-palette.advanced")
        #expect(r.eligibleCount == 18 && r.excludedCount == 6 && r.residualCount == 8)
        // 1F5287, A3B29A and C17B60 tie at 4: 1F5287 is lowest.
        #expect(hexes(r) == ["#FAFAF5 6", "#1F5287 4"])
        let s = try scene("image-palette.advanced")
        let residual = groups(s.elements).first { $0.id == "residual" }!
        #expect(meta(residual, "residual") == "8" && meta(residual, "eligible") == "18")
    }

    @Test func alphaZeroNeverCounts() throws {
        let img = try image([[RGBA8(9, 9, 9, 0), RGBA8(9, 9, 9, 255), RGBA8(1, 2, 3, 128)]])
        let all = try PaletteExtractor.extract(img, PaletteExtraction(algorithm: .histogramRGB8, maxColors: 4, minimumAlpha: 0))
        #expect(all.eligibleCount == 2 && all.excludedCount == 1)
        let opaque = try PaletteExtractor.extract(img, PaletteExtraction(algorithm: .histogramRGB8, maxColors: 4, minimumAlpha: 255))
        #expect(opaque.eligibleCount == 1 && opaque.excludedCount == 2 && hexes(opaque) == ["#090909 1"])
    }

    @Test func emptyPopulationIsAnErrorNotABlackSwatch() throws {
        let img = try image([[RGBA8(0, 0, 0, 0), RGBA8(255, 255, 255, 0)]])
        expectError(.emptyPopulation) {
            _ = try PaletteExtractor.extract(img, PaletteExtraction(algorithm: .histogramRGB8, maxColors: 2))
        }
    }

    @Test func fewerColoursThanRequestedAreNotPadded() throws {
        let img = try image([[RGBA8(1, 1, 1), RGBA8(1, 1, 1)]])
        let r = try PaletteExtractor.extract(img, PaletteExtraction(algorithm: .histogramRGB8, maxColors: 8))
        #expect(hexes(r) == ["#010101 2"] && r.residualCount == 0)
        let m = try PaletteExtractor.extract(img, PaletteExtraction(algorithm: .medianCutRGB8, maxColors: 8))
        #expect(hexes(m) == ["#010101 2"])
    }

    @Test func regionsAreHalfOpenAndBounded() throws {
        let inside = try resolve(request("image-palette", input: paletteInput.replacingOccurrences(of: "REGION", with: #"{"kind": "pixelRect", "x": 4, "y": 0, "width": 2, "height": 4}"#)))
        guard case .imagePalette(_, let r, _, _, _, _) = inside.content else { Issue.record(); return }
        #expect(hexes(r) == ["#FAFAF5 6", "#A3B29A 2"] && r.eligibleCount == 8)
        expectError(.invalidValue) {
            _ = try resolve(request("image-palette", input: paletteInput.replacingOccurrences(of: "REGION", with: #"{"kind": "pixelRect", "x": 4, "y": 0, "width": 3, "height": 4}"#)))
        }
        expectError(.unknownImage) {
            _ = try resolve(request("image-palette", input: paletteInput.replacingOccurrences(of: "REGION", with: #"{"kind": "fullImage"}"#)
                .replacingOccurrences(of: "four-blocks", with: "nowhere")))
        }
        expectError(.invalidValue) {
            _ = try request("image-palette", input: paletteInput.replacingOccurrences(of: "REGION", with: #"{"kind": "fullImage"}"#)
                .replacingOccurrences(of: "allPixels", with: "random"))
        }
        expectError(.invalidValue) {
            _ = try request("image-palette", input: paletteInput.replacingOccurrences(of: "REGION", with: #"{"kind": "fullImage"}"#)
                .replacingOccurrences(of: "candidate-1", with: "candidate-2"))
        }
    }

    @Test func medianCutIsPinned() throws {
        // Two equal clusters: ranked by population, then RGB.
        let split = try image([[RGBA8(255, 255, 255), RGBA8(255, 255, 255), RGBA8(0, 0, 0), RGBA8(0, 0, 0)]])
        #expect(hexes(try PaletteExtractor.extract(split, PaletteExtraction(algorithm: .medianCutRGB8, maxColors: 2))) == ["#000000 2", "#FFFFFF 2"])
        // Means round half to even: 0.5 → 0, 1.5 → 2.
        let low = try image([[RGBA8(0, 0, 0), RGBA8(1, 0, 0)]])
        #expect(hexes(try PaletteExtractor.extract(low, PaletteExtraction(algorithm: .medianCutRGB8, maxColors: 1))) == ["#000000 2"])
        let high = try image([[RGBA8(1, 0, 0), RGBA8(2, 0, 0)]])
        #expect(hexes(try PaletteExtractor.extract(high, PaletteExtraction(algorithm: .medianCutRGB8, maxColors: 1))) == ["#020000 2"])
        // The showcase crop, cross-checked with an independent script.
        let r = try palette("image-palette.showcase")
        #expect(r.eligibleCount == 36 && r.region == PixelRegion(x: 1, y: 0, width: 6, height: 6))
        #expect(hexes(r) == ["#1D4C7E 11", "#C17B60 8", "#FAFAF5 7", "#A3B29A 6", "#D9AC54 4"])
        #expect(r.colors.map(\.members) == [2, 1, 1, 1, 1])
        #expect(try spec("image-palette.showcase").diagnostics.contains { $0.code == .clusterPopulation })
    }

    @Test func proportionBasisIsRecounted() throws {
        let basis = #"{"kind": "imagePopulation", "imageID": "four-blocks", "algorithm": "histogramRGB8", "algorithmVersion": "candidate-1", "region": {"kind": "fullImage"}, "alphaPolicy": {"kind": "excludeTransparent", "minimumAlpha": 255}, "sampling": {"kind": "allPixels"}, "workingSpace": "srgb"}"#
        func strip(_ entries: String, denominator: Int, residual: Int) throws -> ColorRequest {
            try request("color-proportion-strip", input: #"{"kind": "colorProportion", "basis": \#(basis), "denominator": \#(denominator), "entries": \#(entries), "residual": \#(residual)}"#)
        }
        _ = try resolve(strip(#"[{"swatch": "ocean", "weight": 8}]"#, denominator: 24, residual: 16))
        expectError(.populationMismatch) {
            _ = try resolve(strip(#"[{"swatch": "ocean", "weight": 9}]"#, denominator: 24, residual: 15))
        }
        expectError(.populationMismatch) {
            _ = try resolve(strip(#"[{"swatch": "ocean", "weight": 8}]"#, denominator: 32, residual: 24))
        }
        expectError(.populationMismatch) {
            _ = try resolve(strip(#"[{"swatch": "ink", "weight": 8}]"#, denominator: 24, residual: 16))
        }
    }
}

func srgb(_ hex: String) throws -> SRGBValue { try SRGBCodec.encode(SRGBCodec.color(hex: hex)) }

@Suite struct Contrast {
    @Test func independentVectors() throws {
        let black = try srgb("#000000"), white = try srgb("#FFFFFF")
        #expect(abs(ContrastMetric.ratio(black, white) - 21) < 1e-12)
        #expect(abs(ContrastMetric.ratio(white, white) - 1) < 1e-12)
        let ink = try srgb("#171F26"), paper = try srgb("#FAFAF5")
        #expect(ContrastMetric.ratio(ink, paper) == ContrastMetric.ratio(paper, ink))
        // WebAIM reference values: #767676 on white 4.54:1, #777777 on white 4.47:1.
        #expect(ContrastMetric.displayText(ContrastMetric.ratio(try srgb("#767676"), white)) == "4.54:1")
        #expect(ContrastMetric.displayText(ContrastMetric.ratio(try srgb("#777777"), white)) == "4.47:1")
        // Independent luminance of mid grey #808080.
        let l = 0.2126 * toLinear(128.0 / 255) + 0.7152 * toLinear(128.0 / 255) + 0.0722 * toLinear(128.0 / 255)
        #expect(abs(ContrastMetric.relativeLuminance(try srgb("#808080")) - l) < 1e-12)
    }

    @Test func displayTruncatesAndVerdictsUseTheExactValue() {
        let aa = ContrastCriterion(level: .AA, textSize: .normal)
        #expect(ContrastMetric.displayText(4.499_999) == "4.49:1" && !aa.isMet(by: 4.499_999))
        #expect(ContrastMetric.displayText(4.5) == "4.50:1" && aa.isMet(by: 4.5))
        #expect(ContrastMetric.displayText(21) == "21.00:1")
        #expect(ContrastCriterion(level: .AA, textSize: .large).threshold == 3)
        #expect(ContrastCriterion(level: .AAA, textSize: .normal).threshold == 7)
        #expect(ContrastCriterion(level: .AAA, textSize: .large).threshold == 4.5)
    }

    @Test func matrixKeepsDirectionAndVerdicts() throws {
        guard case .contrastMatrix(let pairs, let c, _, _, _) = try spec("color-contrast-matrix.advanced").content else { Issue.record(); return }
        #expect(pairs.count == 3 && pairs.allSatisfy { $0.count == 3 } && c?.threshold == 4.5)
        #expect(pairs[0].map(\.background.swatch.id) == ["white", "paper", "sand"])
        #expect(pairs.map { $0[0].foreground.swatch.id } == ["ink", "ocean", "terra"])
        #expect(pairs[2].map(\.meetsCriterion) == [false, false, false] && pairs[0].map(\.meetsCriterion) == [true, true, true])
        let svg = try SVGRenderer().render(scene("color-contrast-matrix.advanced"))
        #expect(svg.contains(">Below AA normal</text>") && svg.contains("Not an accessibility certification"))
    }

    @Test func failures() {
        let metric = #""metric": {"id": "wcag22-relative-luminance-contrast", "version": "candidate-1", "workingSpace": "srgb", "compositing": {"kind": "opaqueOnly"}}"#
        expectError(.invalidValue) {
            _ = try request("color-contrast-matrix", input: #"{"kind": "contrastMatrix", "foregrounds": ["ink"], "backgrounds": ["paper"], "metric": {"id": "apca", "version": "1", "workingSpace": "srgb", "compositing": {"kind": "opaqueOnly"}}, "criterion": {"kind": "none"}}"#)
        }
        expectError(.invalidValue) {
            _ = try request("color-contrast-matrix", input: #"{"kind": "contrastMatrix", "foregrounds": ["ink"], "backgrounds": ["paper"], "metric": {"id": "wcag22-relative-luminance-contrast", "version": "candidate-1", "workingSpace": "srgb", "compositing": {"kind": "sourceOver"}}, "criterion": {"kind": "none"}}"#)
        }
        expectError(.invalidValue) {
            _ = try resolve(request("color-contrast-matrix", input: #"{"kind": "contrastMatrix", "foregrounds": ["ink"], "backgrounds": ["paper"], \#(metric), "criterion": {"kind": "none"}}"#,
                                    parameters: #"{"showCriterion": true}"#))
        }
        expectError(.duplicateID) {
            _ = try resolve(request("color-contrast-matrix", input: #"{"kind": "contrastMatrix", "foregrounds": ["ink", "ink"], "backgrounds": ["paper"], \#(metric), "criterion": {"kind": "none"}}"#))
        }
        expectError(.unknownSwatch) {
            _ = try resolve(request("color-contrast-matrix", input: #"{"kind": "contrastMatrix", "foregrounds": ["nobody"], "backgrounds": ["paper"], \#(metric), "criterion": {"kind": "none"}}"#))
        }
    }
}
