// SPDX-License-Identifier: Apache-2.0
import ColorGraphics
import ColorGraphicsCore
import ColorGraphicsDiagrams
import DiagramKit
import Foundation
import Testing

/// `DiagramRequest.style`: the sheet takes the colours of the document, the swatches never do.
@Suite struct DocumentStyleTests {
    static let dark = DiagramStyle(ink: DiagramColor(hex: "#F5F5F7"), background: DiagramColor(hex: "#1C1C1E"), accent: DiagramColor(hex: "#ABCDEF"),
                                   palette: ["#ABCDEF", "#FEDCBA"].compactMap { DiagramColor(hex: $0) })

    func svg(_ source: String, _ style: DiagramStyle?) throws -> String {
        try ColorDiagramEngine.drawing(for: DiagramRequest(language: .color, source: source, style: style)).svg
    }

    @Test func theSheetChangesAndTheSwatchesDoNot() throws {
        let plain = try svg(paletteSource, nil), styled = try svg(paletteSource, Self.dark)
        #expect(try svg(paletteSource, DiagramStyle()) == plain)
        for swatch in ["#663399", "#1F5287"] {
            let fill = "fill=\"\(swatch)\""
            #expect(styled.components(separatedBy: fill).count == plain.components(separatedBy: fill).count && styled.contains(fill))
        }
        #expect(styled.contains("fill=\"#1C1C1E\"") && styled.contains("#F5F5F7"))
        for left in ["#1F2328", "#59636E", "#FFFFFF", "#000000", "#F3F4F6", "#AEB6BF"] { #expect(!styled.contains(left), "\(left)") }
        #expect(!styled.contains("#ABCDEF") && !styled.contains("#FEDCBA"), "accent and palette would look like data")
    }

    /// A swatch in the very colour of the sheet's text is still a swatch.
    @Test func aSwatchInTheInkOfTheSheetStays() throws {
        let source = #"""
        {"context": {"swatches": [{"id": "a", "color": {"space": "srgb", "components": [0.12156862745098039, 0.13725490196078433, 0.1568627450980392]}}]},
         "request": {"schemaVersion": 1, "profile": "color-swatch", "input": {"kind": "swatch", "swatch": "a"},
                     "frame": {"width": 320, "height": 240}, "parameters": {"labelFields": ["name"]}}}
        """#
        #expect(try svg(source, Self.dark).contains("fill=\"#1F2328\""))
    }

    @Test func missingColoursSuitTheOthers() {
        #expect(SheetColors.styled(background: "#101418").ink == "#FFFFFF")
        #expect(SheetColors.styled(background: "#FFF4D6").ink == SheetColors.refined.ink)
        #expect(SheetColors.styled(ink: "#FFFFFF").background == SheetColors.refined.ink && !SheetColors.styled(ink: "#FFFFFF").paintsBackground)
        #expect(SheetColors.styled() == .refined && SheetColors.styled(finish: .plain) == .light)
    }
}
