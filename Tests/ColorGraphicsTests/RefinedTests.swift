// SPDX-License-Identifier: Apache-2.0
import ColorGraphics
import ColorGraphicsCore
import ColorGraphicsSVG
import Foundation
import Testing

/// The refined finish over every specimen, and over cases with many colours, long names and tiny parts.
@Suite struct RefinedTests {
    static let catalogues: [ColorSpecimenCatalog] = {
        let tests = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        let root = tests.deletingLastPathComponent().deletingLastPathComponent()
        return [root.appendingPathComponent("Examples/Catalog/R1/specimens.json"), tests.appendingPathComponent("Refined/hard-cases.json")]
            .map { try! ColorSpecimenCatalog.decode(Data(contentsOf: $0)) }
    }()

    private func scenes(sheet: SheetColors? = nil, notes: Bool? = nil) throws -> [(id: String, frame: Double, scene: ColorScene)] {
        try Self.catalogues.flatMap { c in
            try c.specimens.map { s in
                let request = try ColorRequest.decode(s.request)
                return (s.id, request.frame.height, try ColorGraphicsEngine.scene(for: request, in: c.context, sheet: sheet, finish: .refined, showsNotes: notes))
            }
        }
    }

    private func texts(_ elements: [SceneElement]) -> [SceneText] {
        elements.flatMap { e -> [SceneText] in
            switch e {
            case .text(let t): [t]
            case .group(let g): texts(g.children)
            default: []
            }
        }
    }

    @Test func everythingStaysOnTheSheetAndNoNameIsCut() throws {
        for (id, frame, s) in try scenes() + scenes(sheet: .refinedDark) {
            #expect(s.height <= frame, "\(id)")
            for t in texts(s.elements) {
                let w = InterMetrics.width(of: t.text, size: t.size, bold: t.bold)
                let x = t.anchor == .start ? t.x : t.anchor == .middle ? t.x - w / 2 : t.x - w
                #expect(x >= -0.01 && x + w <= s.width + 0.01 && t.y <= s.height && t.y - t.size * 0.76 >= 0, "\(id): \(t.text)")
            }
            let cut = s.diagnostics.filter { $0.code == .labelTruncated }
            #expect(cut.isEmpty, "\(id): \(cut)")
        }
    }

    private struct Box {
        let name: String
        let left, right, top, bottom: Double

        func overlaps(_ other: Box) -> Bool { left < other.right && other.left < right && top < other.bottom && other.top < bottom }
    }

    @Test func namesDoNotOverlap() throws {
        for (id, _, s) in try scenes() {
            let boxes = texts(s.elements).filter { !$0.text.isEmpty }.map { t -> Box in
                let w = InterMetrics.width(of: t.text, size: t.size, bold: t.bold)
                let x = t.anchor == .start ? t.x : t.anchor == .middle ? t.x - w / 2 : t.x - w
                return Box(name: t.text, left: x, right: x + w, top: t.y - t.size * 0.7, bottom: t.y)
            }
            for (i, a) in boxes.enumerated() {
                for b in boxes[(i + 1)...] { #expect(!a.overlaps(b), "\(id): \(a.name) and \(b.name)") }
            }
        }
    }

    @Test func notesAreInTheDrawingOrInTheSummary() throws {
        let quiet = try scenes(), full = try scenes(notes: true)
        for (a, b) in zip(quiet, full) where a.id.hasPrefix("color-vision") {
            #expect(!texts(a.scene.elements).contains { $0.text.contains("clinical") } && a.scene.summary.contains("clinical"), "\(a.id)")
            #expect(texts(b.scene.elements).contains { $0.text.contains("clinical") }, "\(b.id)")
        }
    }

    @Test func coloursAreTheSameInBothFinishes() throws {
        func hexes(_ elements: [SceneElement]) -> [String] {
            elements.flatMap { e -> [String] in
                guard case .group(let g) = e else { return [] }
                return [g.id + g.metadata.map { $0.key + $0.value }.joined()] + hexes(g.children)
            }
        }
        for c in Self.catalogues {
            for s in c.specimens {
                let request = try ColorRequest.decode(s.request)
                let plain = try ColorGraphicsEngine.scene(for: request, in: c.context, finish: .plain), refined = try ColorGraphicsEngine.scene(for: request, in: c.context, finish: .refined)
                #expect(Set(hexes(plain.elements)) == Set(hexes(refined.elements)), "\(s.id)")
            }
        }
    }

    @Test func aRefinedDrawingIsSetInInter() throws {
        let s = try scenes()[0].scene
        let svg = try SVGRenderer().render(s)
        #expect(svg.contains("font-family=\"Inter,") && svg.contains("font-weight=\"600\"") && s.receipt.fontProfile == InterMetrics.profile)
    }
}
