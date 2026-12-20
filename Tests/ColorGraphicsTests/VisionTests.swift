// SPDX-License-Identifier: Apache-2.0
import ColorGraphics
import ColorGraphicsCore
import ColorGraphicsSVG
import Foundation
import Testing

// CG05 gate: the colour-vision preview against independent arithmetic on
// the published matrices, tabulated severities only, clipping recorded,
// sources unchanged, and the wording of the limits.

@Suite struct VisionPreview {
    @Test func deuteranopiaOfPureRedMatchesThePaperMatrix() throws {
        let red = try srgb("#FF0000")
        let r = try MachadoModel.simulate(red, .deutan, severity: 1)
        // Row sums of the first column of the deuteranopia matrix (Machado 2009, severity 1.0).
        let expected = [0.367322, 0.280085, 0.0].map(toEncoded)
        for (a, b) in zip(r.value.components, expected) { #expect(abs(a - b) < 1e-9) }
        #expect(abs(r.excursion - 0.011820) < 1e-9, "blue fell below 0 by 0.01182 and was clipped")
    }

    @Test func severityZeroIsTheIdentityAndGreysStayGrey() throws {
        let ocean = try srgb("#1F5287")
        for d in VisionDeficiency.allCases {
            #expect(try MachadoModel.simulate(ocean, d, severity: 0).value.hex == "#1F5287")
        }
        // Rows of every matrix sum to ~1: neutral greys stay neutral within the published 6-digit rounding.
        for d in VisionDeficiency.allCases {
            let g = try MachadoModel.simulate(try srgb("#808080"), d, severity: 1).value.bytes
            #expect(g.allSatisfy { abs(Int($0) - 128) <= 1 }, "\(d) \(g)")
        }
    }

    @Test func onlyTabulatedSeverities() {
        expectError(.invalidValue) { _ = try MachadoModel.matrix(.protan, severity: 0.25) }
        expectError(.invalidValue) { _ = try MachadoModel.matrix(.protan, severity: 1.1) }
        #expect((try? MachadoModel.matrix(.tritan, severity: 0.7)) != nil)
    }

    @Test func specimenKeepsSourcesAndLabelsLimits() throws {
        guard case .visionPreview(let cells, _, _, _) = try spec("color-vision-preview.advanced").content else { Issue.record(); return }
        #expect(cells.count == 4 && cells.allSatisfy { $0.count == 4 })
        #expect(cells[0].map { $0.value?.hex } == cells[0].map { $0.swatch.appearance.value?.hex }, "original row is the source")
        let svg = try SVGRenderer().render(scene("color-vision-preview.showcase"))
        #expect(svg.contains("no clinical assessment") && svg.contains(">severity 0.5</text>"))
    }

    @Test func failures() {
        let model = #""model": {"id": "machado-oliveira-fernandes-2009", "revision": "reference-paper-2009", "workingSpace": "srgb", "outputPolicy": "qualified-preview-only"}"#
        expectError(.invalidValue) {
            _ = try request("color-vision-preview", input: #"{"kind": "visionPreview", "swatches": ["ocean"], "model": {"id": "brettel-1997", "revision": "x", "workingSpace": "srgb", "outputPolicy": "qualified-preview-only"}, "modes": [{"kind": "original"}]}"#)
        }
        expectError(.invalidValue) {
            _ = try resolve(request("color-vision-preview", input: #"{"kind": "visionPreview", "swatches": ["ocean"], \#(model), "modes": [{"kind": "deutan", "severity": 0.33}]}"#))
        }
        expectError(.duplicateID) {
            _ = try resolve(request("color-vision-preview", input: #"{"kind": "visionPreview", "swatches": ["ocean"], \#(model), "modes": [{"kind": "deutan", "severity": 1}, {"kind": "deutan", "severity": 1}]}"#))
        }
        expectError(.invalidValue) {
            _ = try request("color-vision-preview", input: #"{"kind": "visionPreview", "swatches": ["ocean"], \#(model), "modes": [{"kind": "achromat", "severity": 1}]}"#)
        }
    }
}
