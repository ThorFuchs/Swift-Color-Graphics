// SPDX-License-Identifier: Apache-2.0
import ColorGraphics
import ColorGraphicsCore
import ColorGraphicsSVG
import ColorKit
import Foundation
import Testing

// CG02B/CG03 gates: denominators and residuals, explicit interpolation
// models against independent vectors, exact sample counts and positions,
// grid integrity, tone keys, HSL coordinates, neutral handling, seam and
// end policies.

/// Independent CSS Color 4 sRGB transfer functions, written for the tests.
func toLinear(_ u: Double) -> Double { u <= 0.04045 ? u / 12.92 : pow((u + 0.055) / 1.055, 2.4) }
func toEncoded(_ l: Double) -> Double { l <= 0.0031308 ? 12.92 * l : 1.055 * pow(l, 1 / 2.4) - 0.055 }

func request(_ profile: String, input: String, parameters: String = "{}", frame: String = #"{"width": 640, "height": 400}"#) throws -> ColorRequest {
    try ColorRequest.decode(json(#"{"schemaVersion": 1, "profile": "\#(profile)", "input": \#(input), "parameters": \#(parameters), "frame": \#(frame)}"#))
}

func resolve(_ r: ColorRequest) throws -> ColorSpec { try ColorResolver.resolve(r, in: catalog.context) }

@Suite struct ProportionStrip {
    @Test func residualStaysVisibleAndUnnormalised() throws {
        guard case .proportionStrip(_, let d, let shares, let residual, _, _) = try spec("color-proportion-strip.advanced").content else { Issue.record(); return }
        #expect(d == 24 && residual == 4 && shares.map(\.weight) == [8, 6, 6])
        let s = try scene("color-proportion-strip.advanced")
        let r = groups(s.elements).first { $0.id == "residual" }!
        #expect(meta(r, "residual") == "4" && meta(r, "denominator") == "24")
        let svg = try SVGRenderer().render(s)
        #expect(svg.contains(">33.3 %</text>") && svg.contains(">16.7 %</text>") && svg.contains(">4 of 24</text>"))
        // four-blocks is bound: the counts were re-run, so nothing is left unverified.
        #expect(!s.diagnostics.contains { $0.code == .unverifiedPopulation })
    }

    @Test func segmentLengthsAreExactShares() throws {
        let s = try scene("color-proportion-strip.simple")
        let widths = groups(s.elements).compactMap { g -> Double? in
            g.children.compactMap { e -> Double? in if case .rect(let r) = e { r.width } else { nil } }.first
        }
        #expect(widths.map { $0 / 592 } == [0.6, 0.3, 0.1].map { $0 * 592 / 592 })
    }

    @Test func failures() throws {
        let entries = #"[{"swatch": "paper", "weight": 60}, {"swatch": "ocean", "weight": 30}]"#
        expectError(.invalidValue) {
            _ = try resolve(request("color-proportion-strip", input: #"{"kind": "colorProportion", "basis": {"kind": "authorTarget", "label": "x"}, "denominator": 100, "entries": \#(entries), "residual": 0}"#))
        }
        expectError(.invalidValue) {
            _ = try resolve(request("color-proportion-strip", input: #"{"kind": "colorProportion", "basis": {"kind": "authorTarget", "label": "x"}, "denominator": 100, "entries": \#(entries), "residual": 10}"#,
                                    parameters: #"{"showResidual": false}"#))
        }
        expectError(.duplicateID) {
            _ = try resolve(request("color-proportion-strip", input: #"{"kind": "colorProportion", "basis": {"kind": "authorTarget", "label": "x"}, "denominator": 100, "entries": [{"swatch": "paper", "weight": 50}, {"swatch": "paper", "weight": 50}], "residual": 0}"#))
        }
        expectError(.invalidValue) {
            _ = try resolve(request("color-proportion-strip", input: #"{"kind": "colorProportion", "basis": {"kind": "authorTarget", "label": "x"}, "denominator": 100, "entries": [{"swatch": "paper", "weight": -10}, {"swatch": "ocean", "weight": 110}], "residual": 0}"#))
        }
    }
}

@Suite struct Gradients {
    @Test func encodedMidpointIsTheChannelMean() throws {
        guard case .gradientSamples(_, let samples, _, _) = try spec("color-gradient-samples.simple").content else { Issue.record(); return }
        #expect(samples.map(\.position) == [0, 0.25, 0.5, 0.75, 1])
        // deep #143357, ice #EAF1F8: (20+234)/2 = 127, (51+241)/2 = 146, (87+248)/2 = 167.5 → 168.
        #expect(samples[2].value.bytes == [127, 146, 168])
        #expect(samples.first!.value.hex == "#143357" && samples.last!.value.hex == "#EAF1F8")
    }

    @Test func linearLightMatchesIndependentVector() throws {
        guard case .gradientSamples(_, let samples, _, _) = try spec("color-gradient-samples.advanced").content else { Issue.record(); return }
        #expect(samples.map(\.position) == [0, 0.12, 0.6, 1])
        // terra #C17B60 → sand #D8C6AA over [0, 0.5]; t = 0.12 is f = 0.24.
        let a: [Double] = [0xC1, 0x7B, 0x60], b: [Double] = [0xD8, 0xC6, 0xAA]
        let want = zip(a, b).map { x, y in toEncoded(toLinear(x / 255) * 0.76 + toLinear(y / 255) * 0.24) }
        for c in 0..<3 { #expect(abs(samples[1].value.components[c] - want[c]) < 1e-9) }
        // And it differs from encoded interpolation.
        let encoded = zip(a, b).map { x, y in (x * 0.76 + y * 0.24) / 255 }
        #expect(abs(samples[1].value.components[1] - encoded[1]) > 0.005)
    }

    @Test func linearPathIsApproximatedAndRecorded() throws {
        let s = try scene("color-gradient-bar.advanced")
        let note = s.diagnostics.first { $0.code == .gradientApproximation }
        #expect(note != nil)
        #expect(try SVGRenderer().render(s).components(separatedBy: "<stop ").count - 1 == 65)
        let exact = try scene("color-gradient-bar.simple")
        #expect(!exact.diagnostics.contains { $0.code == .gradientApproximation })
        #expect(try SVGRenderer().render(exact).contains(##"<stop offset="0" stop-color="#143357"/><stop offset="1" stop-color="#EAF1F8"/>"##))
    }

    @Test func failures() {
        let two = #"[{"position": 0, "swatch": "deep"}, {"position": 1, "swatch": "ice"}]"#
        expectError(.invalidValue) {
            _ = try resolve(request("color-gradient-bar", input: #"{"kind": "gradient", "interpolation": "srgb-encoded", "stops": [{"position": 0.1, "swatch": "deep"}, {"position": 1, "swatch": "ice"}]}"#))
        }
        expectError(.invalidValue) {
            _ = try resolve(request("color-gradient-bar", input: #"{"kind": "gradient", "interpolation": "srgb-encoded", "stops": [{"position": 0, "swatch": "deep"}, {"position": 0.5, "swatch": "sky"}, {"position": 0.5, "swatch": "sand"}, {"position": 1, "swatch": "ice"}]}"#))
        }
        expectError(.unavailablePreview) {
            _ = try resolve(request("color-gradient-bar", input: #"{"kind": "gradient", "interpolation": "srgb-encoded", "stops": [{"position": 0, "swatch": "studio-ink"}, {"position": 1, "swatch": "ice"}]}"#))
        }
        expectError(.invalidValue) {
            _ = try request("color-gradient-bar", input: #"{"kind": "gradient", "domain": [0, 2], "interpolation": "srgb-encoded", "stops": \#(two)}"#)
        }
        expectError(.invalidValue) {
            _ = try request("color-gradient-bar", input: #"{"kind": "gradient", "interpolation": "oklch", "stops": \#(two)}"#)
        }
        expectError(.invalidValue) {
            _ = try request("color-gradient-samples", input: #"{"kind": "gradient", "interpolation": "srgb-encoded", "stops": \#(two)}"#,
                            parameters: #"{"sampleCount": 3, "sampleRule": {"kind": "explicit", "positions": [0, 1]}}"#)
        }
        expectError(.invalidValue) {
            _ = try request("color-gradient-samples", input: #"{"kind": "gradient", "interpolation": "srgb-encoded", "stops": \#(two)}"#,
                            parameters: #"{"sampleCount": 2, "sampleRule": {"kind": "explicit", "positions": [0.5, 0.2]}}"#)
        }
        expectError(.invalidValue) {
            _ = try request("color-gradient-samples", input: #"{"kind": "gradient", "interpolation": "srgb-encoded", "stops": \#(two)}"#,
                            parameters: #"{"sampleCount": 1}"#)
        }
    }
}

@Suite struct GridAndTones {
    @Test func missingCellIsExplicit() throws {
        let s = try scene("direct-color-grid.advanced")
        let cell = groups(s.elements).first { $0.id == "cell-1-2" }!
        #expect(meta(cell, "state") == "missing" && meta(cell, "hex") == nil)
        #expect(meta(groups(s.elements).first { $0.id == "cell-1-3" }!, "hex") == "#000000")
        #expect(s.diagnostics.contains { $0.code == .missingCell })
    }

    @Test func gridFailures() {
        expectError(.invalidValue) {
            _ = try resolve(request("direct-color-grid", input: #"{"kind": "grid", "cells": [["ocean", "sky"], ["terra"]], "rowKeys": ["A", "B"], "columnKeys": ["1", "2"]}"#))
        }
        expectError(.invalidValue) {
            _ = try resolve(request("direct-color-grid", input: #"{"kind": "grid", "cells": [["ocean", "sky"]], "rowKeys": ["A", "B"], "columnKeys": ["1", "2"]}"#))
        }
        expectError(.duplicateID) {
            _ = try resolve(request("direct-color-grid", input: #"{"kind": "grid", "cells": [["ocean", "sky"]], "rowKeys": ["A"], "columnKeys": ["1", "1"]}"#))
        }
    }

    @Test func toneKeysKeepDeclaredOrder() throws {
        guard case .toneScale(_, _, let steps, _, _) = try spec("color-tone-scale.advanced").content else { Issue.record(); return }
        #expect(steps.map(\.index) == [50, 100, 400, 700, 950])
        #expect(steps.map(\.swatch.swatch.id) == ["ice", "mist", "sky", "ocean", "deep"])
        expectError(.invalidValue) {
            _ = try resolve(request("color-tone-scale", input: #"{"kind": "toneScale", "family": "f", "indexMeaning": "m", "steps": [{"index": 2, "swatch": "sky"}, {"index": 1, "swatch": "ice"}]}"#))
        }
    }
}

@Suite struct Hues {
    @Test func hslVectors() {
        #expect(HSLCoordinates.encodedSRGB(hue: 0, saturation: 1, lightness: 0.5) == [1, 0, 0])
        #expect(HSLCoordinates.encodedSRGB(hue: 120, saturation: 1, lightness: 0.25) == [0, 0.5, 0])
        #expect(HSLCoordinates.encodedSRGB(hue: 210, saturation: 0.5, lightness: 0.5) == [0.25, 0.5, 0.75])
        #expect(HSLCoordinates.encodedSRGB(hue: -150, saturation: 0.5, lightness: 0.5) == [0.25, 0.5, 0.75])
        // #1F5287: max is blue, h = ((31 − 82) / 104 + 4) · 60 = 210.577°; l = 166/510; s = (104/255) / (1 − |2l − 1|).
        let ocean = HSLCoordinates(encodedSRGB: [31.0 / 255, 82.0 / 255, 135.0 / 255])
        #expect(abs(ocean.hue! - 210.576923) < 1e-5)
        #expect(abs(ocean.saturation - (104.0 / 255) / (1 - abs(2 * 166.0 / 510 - 1))) < 1e-12)
        #expect(HSLCoordinates(encodedSRGB: [0.5, 0.5, 0.5]).hue == nil)
        #expect(HSLCoordinates(encodedSRGB: [1, 1, 1]).hue == nil)
    }

    @Test func neutralsAreListedNotPlacedAtRed() throws {
        guard case .hueWheel(let entries, _, _, let neutral, _, _) = try spec("color-hue-wheel.advanced").content else { Issue.record(); return }
        #expect(neutral == .separateList)
        #expect(entries.filter { $0.hsl.hue == nil }.map(\.swatch.swatch.id) == ["black", "white"])
        let ids = groups(try scene("color-hue-wheel.advanced").elements).map(\.id)
        #expect(ids.contains("neutral-black") && ids.contains("neutral-white") && !ids.contains("hue-black"))
    }

    @Test func wheelFailures() {
        expectError(.unavailablePreview) {
            _ = try resolve(request("color-hue-wheel", input: #"{"kind": "hueWheel", "swatches": ["ocean", "studio-ink"]}"#))
        }
        expectError(.unknownSwatch) {
            _ = try resolve(request("color-hue-wheel", input: #"{"kind": "hueWheel", "swatches": ["ocean", "gold"], "relations": [{"from": "ocean", "to": "teal", "label": "x"}]}"#))
        }
        expectError(.invalidValue) {
            _ = try request("color-hue-wheel", input: #"{"kind": "hueWheel", "swatches": ["ocean"]}"#, parameters: #"{"model": "okhsl"}"#)
        }
    }

    func spectrum(_ sampling: String, span: Double = 270, s: Double = 0.8, l: Double = 0.5, layout: String = "swatchStrip") throws -> ColorSpec {
        try resolve(request("color-hue-spectrum", input: #"{"kind": "hueSpectrum", "model": "hsl-srgb", "startHue": 0, "spanDegrees": \#(span), "saturation": \#(s), "lightness": \#(l), "sampling": \#(sampling)}"#,
                            parameters: #"{"layout": "\#(layout)"}"#))
    }

    @Test func endPolicies() throws {
        guard case .hueSpectrum(_, let partial, _, _, _) = try spec("color-hue-spectrum.simple").content,
              case .hueSpectrum(_, let full, _, _, _) = try spec("color-hue-spectrum.advanced").content else { Issue.record(); return }
        #expect(partial.map(\.hue) == [0, 45, 90, 135, 180, 225, 270])
        #expect(full.map(\.hue) == stride(from: 0.0, to: 360, by: 30).map { $0 })
        guard case .hueSpectrum(_, let backwards, _, _, _) = try spectrum(#"{"kind": "discrete", "count": 3, "endPolicy": "includeBoth"}"#, span: -90).content else { Issue.record(); return }
        #expect(backwards.map { HSLCoordinates.normalized($0.hue) } == [0, 315, 270])
    }

    @Test func spectrumFailures() {
        expectError(.invalidValue) { _ = try spectrum(#"{"kind": "discrete", "count": 12, "endPolicy": "includeBoth"}"#, span: 360) }
        expectError(.invalidValue) { _ = try spectrum(#"{"kind": "discrete", "count": 5, "endPolicy": "includeBoth"}"#, s: 0) }
        expectError(.invalidValue) { _ = try spectrum(#"{"kind": "discrete", "count": 5, "endPolicy": "includeBoth"}"#, l: 1) }
        expectError(.invalidValue) { _ = try spectrum(#"{"kind": "continuous"}"#) }
        expectError(.invalidValue) { _ = try spectrum(#"{"kind": "continuous"}"#, layout: "ring") }
        expectError(.invalidValue) { _ = try spectrum(#"{"kind": "discrete", "count": 1, "endPolicy": "includeBoth"}"#) }
    }

    @Test func continuousArcRecordsItsBands() throws {
        let s = try scene("color-hue-spectrum.showcase")
        #expect(s.diagnostics.contains { $0.code == .gradientApproximation && $0.message.contains("270 bands") })
    }
}
