// SPDX-License-Identifier: Apache-2.0
import ColorGraphicsCore
import ColorGraphicsDiagrams
import DiagramKit
import Foundation
import Testing
#if canImport(CoreGraphics) && canImport(CoreText)
import ColorGraphicsPDF
#endif

let paletteSource = #"""
{"context": {"swatches": [{"id": "a", "catalogRef": {"namespace": "css-named-color", "edition": "css-color-4", "entryID": "rebeccapurple"}, "resolution": "unavailable"},
                          {"id": "b", "color": {"space": "srgb", "components": [0.12156862745098039, 0.3215686274509804, 0.5294117647058824]}}]},
 "bind": ["css-named-color"],
 "request": {"schemaVersion": 1, "profile": "color-palette", "input": {"kind": "palette", "swatches": ["a", "b"]},
             "frame": {"width": 480, "height": 240}, "parameters": {"layout": "strip", "labelFields": ["name", "hex"]}}}
"""#

@Suite struct ColorDiagramEngineTests {
    @MainActor @Test func descriptor() {
        let d = ColorDiagramEngine.descriptor
        #expect(d.language.id == "color" && d.fenceNames == ["color"] && d.fileExtensions == ["color.json"] && !d.supportsDarkAppearance)
        #expect((try? DiagramRegistry(ColorDiagramEngine.registrations)) != nil)
    }

    @Test func drawsSVGWithChartSizeAndPrefix() throws {
        let drawing = try ColorDiagramEngine.drawing(for: DiagramRequest(language: .color, source: paletteSource))
        #expect(drawing.scene.width == 480 && drawing.svg.contains("#663399") && drawing.svg.contains("#1F5287"))
        let sized = try ColorDiagramEngine.drawing(for: DiagramRequest(language: .color, source: paletteSource,
                                                                      chartSize: DiagramSize(width: 600, height: 300), idPrefix: "doc1"))
        #expect(sized.scene.width == 600 && sized.scene.height < 300 && sized.svg.contains("doc1-"))
    }

    /// The refined finish is the default; the plain one fills the frame and has every technical line.
    @Test func theFinishCanBeChosen() throws {
        let request = DiagramRequest(language: .color, source: paletteSource, chartSize: DiagramSize(width: 600, height: 300))
        let standard = try ColorDiagramEngine.drawing(for: request), plain = try ColorDiagramEngine.drawing(for: request, finish: .plain)
        #expect(try ColorDiagramEngine.drawing(for: request, finish: .refined).svg == standard.svg)
        #expect(standard.svg.contains("Inter,") && !plain.svg.contains("Inter,") && plain.scene.height == 300)
    }

    @Test func errorsArePositionedParseErrors() {
        func failure(_ source: String, chartSize: DiagramSize? = nil, idPrefix: String? = nil) -> DiagramError? {
            do { _ = try ColorDiagramEngine.drawing(for: DiagramRequest(language: .color, source: source, chartSize: chartSize, idPrefix: idPrefix)); return nil }
            catch { return error }
        }
        guard case .parse(let d)? = failure(#"{"context": {"swatches": []}}"#) else { Issue.record(); return }
        #expect(d.message.contains("/request"))
        guard case .parse(let u)? = failure(paletteSource.replacingOccurrences(of: "rebeccapurple", with: "nope")) else { Issue.record(); return }
        #expect(u.message.hasPrefix("unknown-catalog-entry"))
        guard case .invalidOptions? = failure(paletteSource, idPrefix: "1bad") else { Issue.record(); return }
        guard case .parse? = failure("not json") else { Issue.record(); return }
        guard case .parse? = failure(paletteSource, chartSize: DiagramSize(width: 0, height: 10)) else { Issue.record(); return }
    }

    @MainActor @Test func artwork() async throws {
        #if canImport(CoreGraphics) && canImport(CoreText)
        let engine = ColorDiagramEngine()
        let artwork = try await engine.render(DiagramRequest(language: .color, source: paletteSource))
        #expect(artwork.width == 480 && artwork.pdf.starts(with: Data("%PDF".utf8)) && artwork.svg != nil)
        #expect(engine.cached(DiagramRequest(language: .color, source: paletteSource)) != nil)
        #else
        guard case .failure(.engine) = ColorDiagramEngine.artwork(for: DiagramRequest(language: .color, source: paletteSource)) else {
            Issue.record("without CoreGraphics the artwork is an engine error"); return
        }
        #endif
    }
}

@Suite struct DiagramExamples {
    static let directory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appendingPathComponent("Examples/Diagrams")

    @Test func everyExampleDraws() throws {
        let files = try FileManager.default.contentsOfDirectory(atPath: Self.directory.path).filter { $0.hasSuffix(".color.json") }.sorted()
        #expect(files.count == 5)
        for file in files {
            let source = try String(contentsOf: Self.directory.appendingPathComponent(file), encoding: .utf8)
            let drawing = try ColorDiagramEngine.drawing(for: DiagramRequest(language: .color, source: source))
            #expect(drawing.svg.hasPrefix("<svg"), "\(file)")
        }
    }
}
