// SPDX-License-Identifier: Apache-2.0
import ColorGraphics
import ColorGraphicsCore
import ColorGraphicsSVG
import Foundation
import Testing

// CG02 gate: Simple/Advanced/Showcase renders of every admitted profile,
// stable order and identity, groups, repeated values, unavailable swatch,
// required/optional roles, mode alignment, alias cycles, text metadata and
// deterministic scene/SVG (goldens).

let repository = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let goldenDirectory = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("Golden")

let catalog: ColorSpecimenCatalog = {
    let data = try! Data(contentsOf: repository.appendingPathComponent("Examples/Catalog/R1/specimens.json"))
    return try! ColorSpecimenCatalog.decode(data)
}()

func specimen(_ id: String) -> ColorSpecimen { catalog.specimens.first { $0.id == id }! }

func spec(_ id: String) throws -> ColorSpec {
    try ColorResolver.resolve(ColorRequest.decode(specimen(id).request), in: catalog.context)
}

func scene(_ id: String) throws -> ColorScene {
    try ColorGraphicsEngine.scene(for: ColorRequest.decode(specimen(id).request), in: catalog.context, finish: .plain)
}

/// All groups of a scene, depth first.
func groups(_ elements: [SceneElement]) -> [SceneGroup] {
    elements.flatMap { e -> [SceneGroup] in
        guard case .group(let g) = e else { return [] }
        return [g] + groups(g.children)
    }
}

func meta(_ g: SceneGroup, _ key: String) -> String? { g.metadata.first { $0.key == key }?.value }

@Suite struct Catalogue {
    static let admitted = catalog.specimens.filter { ColorProfile.allCases.map(\.rawValue).contains(profileName($0)) }

    static func profileName(_ s: ColorSpecimen) -> String {
        if case .object(let o) = s.request, case .string(let p)? = o["profile"] { return p }
        return ""
    }

    @Test func everyAdmittedProfileHasThreeTiers() {
        for profile in ColorProfile.allCases {
            let tiers = Self.admitted.filter { Self.profileName($0) == profile.rawValue }.map(\.tier)
            #expect(tiers.sorted() == ["advanced", "showcase", "simple"], "\(profile)")
        }
        #expect(Self.admitted.count == 45 && Self.admitted.count == catalog.specimens.count)
    }

    @Test func laterWavesAreReportedAsPlanned() {
        for s in catalog.specimens where !Self.admitted.contains(s) {
            #expect(throws: ColorGraphicsError.self) { try ColorRequest.decode(s.request) }
            do { _ = try ColorRequest.decode(s.request) } catch let e as ColorGraphicsError {
                #expect(e.code == .plannedProfile, "\(s.id): \(e)")
            } catch {}
        }
    }

    @Test(arguments: admitted.map(\.id))
    func goldenSVG(_ id: String) throws {
        try compare(SVGRenderer().render(scene(id)), again: SVGRenderer().render(scene(id)), id, in: goldenDirectory)
    }

    @Test(arguments: admitted.map(\.id))
    func refinedGoldenSVG(_ id: String) throws {
        func svg() throws -> String {
            try SVGRenderer().render(ColorGraphicsEngine.scene(for: ColorRequest.decode(specimen(id).request), in: catalog.context))
        }
        try compare(svg(), again: svg(), id, in: goldenDirectory.appendingPathComponent("Refined"))
    }

    private func compare(_ svg: String, again: String, _ id: String, in directory: URL) throws {
        #expect(again == svg, "rendering is deterministic")
        let url = directory.appendingPathComponent("\(id).svg")
        if ProcessInfo.processInfo.environment["UPDATE_GOLDEN"] == "1" {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            try Data(svg.utf8).write(to: url)
            return
        }
        let golden = try String(contentsOf: url, encoding: .utf8)
        #expect(svg == golden, "\(id) differs from its golden; run UPDATE_GOLDEN=1 swift test and review")
    }

    @Test(arguments: admitted.map(\.id))
    func everythingStaysInsideTheFrame(_ id: String) throws {
        let s = try scene(id)
        func check(_ elements: [SceneElement]) {
            for e in elements {
                switch e {
                case .rect(let r):
                    #expect(r.x >= -0.01 && r.y >= -0.01 && r.x + r.width <= s.width + 0.01 && r.y + r.height <= s.height + 0.01, "\(id) rect \(r)")
                case .text(let t):
                    let w = HelveticaMetrics.width(of: t.text, size: t.size, bold: t.bold)
                    let x0 = t.anchor == .start ? t.x : t.anchor == .middle ? t.x - w / 2 : t.x - w
                    #expect(x0 >= -0.01 && x0 + w <= s.width + 0.01 && t.y <= s.height && t.y - t.size >= 0, "\(id) text \(t.text)")
                case .line(let l):
                    #expect(min(l.x1, l.x2) >= -0.01 && min(l.y1, l.y2) >= -0.01 && max(l.x1, l.x2) <= s.width + 0.01 && max(l.y1, l.y2) <= s.height + 0.01, "\(id) line")
                case .circle(let c):
                    #expect(c.cx - c.r >= -0.01 && c.cy - c.r >= -0.01 && c.cx + c.r <= s.width + 0.01 && c.cy + c.r <= s.height + 0.01, "\(id) circle")
                case .path(let p):
                    for command in p.commands {
                        switch command {
                        case .move(let x, let y), .line(let x, let y), .arc(_, _, _, let x, let y):
                            #expect(x >= -0.01 && y >= -0.01 && x <= s.width + 0.01 && y <= s.height + 0.01, "\(id) path")
                        case .close: break
                        }
                    }
                case .group(let g): check(g.children)
                }
            }
        }
        check(s.elements)
    }
}

@Suite struct SwatchAndPalette {
    @Test func swatchKeepsAuthorLiteral() throws {
        let s = try scene("color-swatch.simple")
        let g = groups(s.elements)[0]
        #expect(meta(g, "swatch-id") == "ocean" && meta(g, "hex") == "#1F5287")
        #expect(s.receipt.colorReference == "xyz-d50.bradford.v1" && s.receipt.outputProfile == "srgb")
    }

    @Test func unavailableReferenceGetsNoColour() throws {
        let s = try scene("color-swatch.showcase")
        let g = groups(s.elements)[0]
        #expect(meta(g, "resolution") == "unavailable" && meta(g, "hex") == nil)
        let fills = g.children.compactMap { e -> SceneFill? in if case .rect(let r) = e { r.fill } else { nil } }
        #expect(fills == [.unavailable])
        #expect(s.diagnostics.contains { $0.code == .unavailablePreview })
        let svg = try SVGRenderer().render(s)
        #expect(svg.contains("data-catalog=\"example.studio-ink@1/SP-01\""))
        #expect(svg.contains(">UNAVAILABLE</text>"))
    }

    @Test func repeatedValuesStayDistinctAndOrdered() throws {
        guard case .palette(let entries, _, _, _) = try spec("color-palette.advanced").content else { Issue.record(); return }
        #expect(entries.map(\.swatch.id) == ["ocean", "ocean-alt", "deep", "paper"])
        #expect(entries[0].appearance == entries[1].appearance)
        let ids = groups(try scene("color-palette.advanced").elements).map(\.id)
        #expect(ids == ["swatch-1-ocean", "swatch-2-ocean-alt", "swatch-3-deep", "swatch-4-paper"])
    }

    @Test func groupsFollowTheInput() throws {
        guard case .palette(_, let groups, let layout, _) = try spec("color-palette.showcase").content else { Issue.record(); return }
        #expect(layout == .groups)
        #expect(groups.map(\.label) == ["Brand", "Neutral", "Accents"])
        #expect(groups.map { $0.entries.map(\.swatch.id) } == [["ocean", "deep", "sky"], ["paper", "ink", "gray"], ["terra", "gold", "sage"]])
    }

    @Test func groupsMustCoverThePalette() throws {
        let request = try ColorRequest(profile: .palette,
                                       input: .palette(swatches: ["ocean", "sky"], groups: [PaletteGroup(id: "g", label: "G", swatches: ["ocean"])]),
                                       frame: ColorFrame(width: 400, height: 300), parameters: .palette(layout: .groups, labels: [.name]))
        expectError(.invalidGroups) { _ = try ColorResolver.resolve(request, in: catalog.context) }
    }

    @Test func unknownSwatchInPalette() throws {
        let request = try ColorRequest(profile: .palette, input: .palette(swatches: ["ocean", "lagoon"], groups: []),
                                       frame: ColorFrame(width: 400, height: 300), parameters: .palette(layout: .strip, labels: [.name]))
        expectError(.unknownSwatch) { _ = try ColorResolver.resolve(request, in: catalog.context) }
    }

    @Test func frameTooSmall() throws {
        let request = try ColorRequest(profile: .palette, input: .palette(swatches: Array(repeating: "ocean", count: 20), groups: []),
                                       frame: ColorFrame(width: 300, height: 200), parameters: .palette(layout: .strip, labels: [.name]))
        expectError(.layoutOverflow) { _ = try ColorGraphicsEngine.scene(for: request, in: catalog.context, finish: .plain) }
    }
}

@Suite struct Tables {
    @Test func pagesKeepRowOrder() throws {
        let s = try scene("color-table.showcase")
        let rows = groups(s.elements).filter { $0.id.hasPrefix("row-") }
        #expect(rows.map { meta($0, "row")! } == (1...12).map(String.init))
        let svg = try SVGRenderer().render(s)
        #expect(svg.contains("Page 1 of 2 · rows 1–6") && svg.contains("Page 2 of 2 · rows 7–12"))
    }

    @Test func absentCatalogueDataIsStated() throws {
        let svg = try SVGRenderer().render(scene("color-table.advanced"))
        #expect(svg.contains(">not catalogued</text>"))
        #expect(svg.contains(">no preview</text>"))
    }
}

@Suite struct Roles {
    @Test func aliasResolvesWithPath() throws {
        guard case .roleBoard(_, let mode, _, _, _) = try spec("color-role-board.showcase").content else { Issue.record(); return }
        guard case .assigned(let s, let path) = mode.role("accent")!.state else { Issue.record(); return }
        #expect(s.swatch.id == "forest" && path == ["secondary"])
    }

    @Test func strictMissingRequiredRoleFails() throws {
        let request = try ColorRequest(profile: .roleBoard, input: .roleBoard(schemaID: "brand", modeID: "brand-incomplete"),
                                       frame: ColorFrame(width: 800, height: 600),
                                       parameters: .roleBoard(missingPolicy: .strict, groupOrder: nil, showPairs: false, labels: [.role]))
        expectError(.missingRequiredRole) { _ = try ColorResolver.resolve(request, in: catalog.context) }
    }

    @Test func annotatedMissingRolesAreExplicit() throws {
        let s = try spec("color-role-board.advanced")
        guard case .roleBoard(_, let mode, _, let pairs, _) = s.content else { Issue.record(); return }
        let missing = mode.roles.filter { $0.state == .missing }.map(\.definition.id)
        #expect(missing == ["primaryContainer", "onPrimaryContainer", "outline", "error", "onError", "accent"])
        #expect(s.diagnostics.filter { $0.code == .missingRequiredRole }.count == 5)
        #expect(s.diagnostics.filter { $0.code == .missingOptionalRole }.count == 1)
        #expect(pairs.count == 4)
        let g = groups(try scene("color-role-board.advanced").elements).first { $0.id == "role-outline" }!
        #expect(meta(g, "state") == "missing" && meta(g, "required") == "true" && meta(g, "hex") == nil)
    }

    @Test func groupOrderMustNameEveryGroup() throws {
        let request = try ColorRequest(profile: .roleBoard, input: .roleBoard(schemaID: "brand", modeID: "brand-light"),
                                       frame: ColorFrame(width: 960, height: 700),
                                       parameters: .roleBoard(missingPolicy: .strict, groupOrder: ["Brand", "Status"], showPairs: false, labels: [.role]))
        expectError(.invalidGroups) { _ = try ColorResolver.resolve(request, in: catalog.context) }
    }

    @Test func themeMatrixAlignsByRoleID() throws {
        guard case .themeMatrix(let schema, let modes, _) = try spec("color-theme-matrix.advanced").content else { Issue.record(); return }
        for m in modes { #expect(m.roles.map(\.definition.id) == schema.roles.map(\.id)) }
        #expect(modes.map { $0.role("primary")!.swatch!.swatch.id } == ["ocean", "sky", "deep"])
        #expect(modes[2].role("accent")!.state == .missing)
        let cells = groups(try scene("color-theme-matrix.advanced").elements).filter { $0.id.hasPrefix("cell-") }
        #expect(cells.count == 33)
    }

    func context(bindings: String) throws -> ColorContext {
        try ColorContext.decode(json("""
        {"swatches": [{"id": "x", "color": {"space": "srgb", "components": [0.2, 0.4, 0.6]}}],
         "roleSchemas": [{"id": "s", "version": 1, "roles": [
            {"id": "a", "label": "A", "required": true}, {"id": "b", "label": "B", "required": true},
            {"id": "c", "label": "C", "required": false}]},
            {"id": "t", "version": 1, "roles": [{"id": "a", "label": "A", "required": true}]}],
         "roleModes": [{"id": "m", "schemaID": "s", "schemaVersion": 1, "bindings": \(bindings)},
                       {"id": "other", "schemaID": "t", "schemaVersion": 1, "bindings": {"a": {"swatch": "x"}}}]}
        """))
    }

    func board(_ policy: MissingPolicy) throws -> ColorRequest {
        try ColorRequest(profile: .roleBoard, input: .roleBoard(schemaID: "s", modeID: "m"), frame: ColorFrame(width: 600, height: 400),
                         parameters: .roleBoard(missingPolicy: policy, groupOrder: nil, showPairs: false, labels: [.role, .name]))
    }

    @Test func aliasCycleFailsUnderEveryPolicy() throws {
        let c = try context(bindings: #"{"a": {"aliasRole": "b"}, "b": {"aliasRole": "a"}}"#)
        expectError(.aliasCycle) { _ = try ColorResolver.resolve(board(.strict), in: c) }
        expectError(.aliasCycle) { _ = try ColorResolver.resolve(board(.annotate), in: c) }
        let selfAlias = try context(bindings: #"{"a": {"aliasRole": "a"}, "b": {"swatch": "x"}}"#)
        expectError(.aliasCycle) { _ = try ColorResolver.resolve(board(.annotate), in: selfAlias) }
    }

    @Test func aliasToUnboundRole() throws {
        let c = try context(bindings: #"{"a": {"aliasRole": "c"}, "b": {"swatch": "x"}}"#)
        expectError(.aliasTargetMissing) { _ = try ColorResolver.resolve(board(.strict), in: c) }
        let s = try ColorResolver.resolve(board(.annotate), in: c)
        #expect(s.diagnostics.contains { $0.code == .aliasTargetMissing })
    }

    @Test func modesOfAnotherSchemaAreRejected() throws {
        let c = try context(bindings: #"{"a": {"swatch": "x"}, "b": {"swatch": "x"}}"#)
        let request = try ColorRequest(profile: .themeMatrix, input: .themeMatrix(schemaID: "s", modeIDs: ["m", "other"]),
                                       frame: ColorFrame(width: 600, height: 400), parameters: .themeMatrix(missingPolicy: .strict, labels: [.role]))
        expectError(.schemaMismatch) { _ = try ColorResolver.resolve(request, in: c) }
        let twice = try ColorRequest(profile: .themeMatrix, input: .themeMatrix(schemaID: "s", modeIDs: ["m", "m"]),
                                     frame: ColorFrame(width: 600, height: 400), parameters: .themeMatrix(missingPolicy: .strict, labels: [.role]))
        expectError(.duplicateID) { _ = try ColorResolver.resolve(twice, in: c) }
    }
}

@Suite struct SVGOutput {
    @Test func textualAlternativesAndNoExternalReferences() throws {
        let svg = try SVGRenderer(idPrefix: "doc1-").render(scene("color-role-board.showcase"))
        #expect(svg.hasPrefix("<svg xmlns=\"http://www.w3.org/2000/svg\""))
        #expect(svg.contains("<title id=\"doc1-title\">Colour roles of brand v1, mode brand-light</title>"))
        #expect(svg.contains("<g id=\"doc1-role-accent\" data-role=\"accent\" data-mode=\"brand-light\" data-required=\"false\" data-alias-path=\"secondary\""))
        #expect(!svg.contains("<script") && !svg.contains("href") && !svg.contains("<style"))
    }

    @Test func invalidPrefixIsRejected() {
        expectError(.invalidValue) { _ = try SVGRenderer(idPrefix: "1\"x") }
    }

    @Test func textIsEscaped() throws {
        let c = try ColorContext(swatches: [Swatch(id: "q", name: "Salt & <Pepper>", value: .color(.srgb(0.5, 0.5, 0.5)))])
        let r = try ColorRequest(profile: .swatch, input: .swatch("q"), frame: ColorFrame(width: 320, height: 240),
                                 parameters: .swatch(labels: [.name], chipShape: .rectangle))
        let svg = try SVGRenderer().render(ColorGraphicsEngine.scene(for: r, in: c, finish: .plain))
        #expect(svg.contains("Salt &amp; &lt;Pepper&gt;") && !svg.contains("<Pepper>"))
    }
}
