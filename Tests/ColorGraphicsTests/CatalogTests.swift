// SPDX-License-Identifier: Apache-2.0
import ColorGraphics
import ColorGraphicsCore
import ColorGraphicsSVG
import ColorKit
import Foundation
import Testing

// CG04 gates: the locked CSS catalogue, exact namespace/edition resolution,
// missing entries and rights, DTCG import (aliases, modes, skipped types,
// rejected forms) and an exact export/import round trip.

let examples = repository.appendingPathComponent("Examples/CG04")

func exampleJSON(_ name: String) throws -> JSONValue { try JSONValue.parse(Data(contentsOf: examples.appendingPathComponent(name))) }

// Swift-Color 0.2 has a `ColorCatalog` of its own.
let css: ColorGraphicsCore.ColorCatalog = try! ColorGraphicsCore.ColorCatalog.cssNamedColors()

/// The CSS example context with the catalogue bound.
let cssContext: ColorContext = try! ColorContext.decode(exampleJSON("context.json"), ignoring: ["note"]).binding([css])

let harbour: DTCG.Import = try! DTCG.importResolver(exampleJSON("harbour.resolver.json"), modifier: "theme", roleGroup: "role",
                                                   schema: ColorContext.decodeRoleSchema(exampleJSON("harbour-ui.schema.json")))

func exampleRequest(_ id: String) throws -> ColorRequest {
    try ColorRequest.decode(Data(contentsOf: examples.appendingPathComponent("requests/\(id).json")))
}

func exampleScene(_ id: String) throws -> ColorScene {
    try ColorGraphicsEngine.scene(for: exampleRequest(id), in: id.hasPrefix("dtcg") ? harbour.context : cssContext, finish: .plain)
}

func context(_ json: String) throws -> ColorContext { try ColorContext.decode(JSONValue.parse(Data(json.utf8))) }

@Suite struct CSSCatalog {
    @Test func lockedContent() throws {
        #expect(css.entries.count == 148 && css.namespace == "css-named-color" && css.edition == "css-color-4")
        #expect(css.entryKind == .definition && css.rights.disposition == .admitted)
        #expect(css.sources.map(\.name) == ["@webref/css", "color-name"] && css.sources.map(\.version) == ["8.8.4", "2.1.1"])
        #expect(css.entry("transparent") == nil && css.entry("currentcolor") == nil)
        // Independent values from CSS Color 4 §6.1.
        for (name, hex) in [("rebeccapurple", "#663399"), ("aliceblue", "#F0F8FF"), ("black", "#000000"), ("white", "#FFFFFF"),
                            ("gray", "#808080"), ("grey", "#808080"), ("lime", "#00FF00"), ("green", "#008000")] {
            #expect(try SRGBCodec.encode(css.entry(name)!.color!).hex == hex, "\(name)")
        }
        let manifest = try JSONValue.parse(Data(contentsOf: repository.appendingPathComponent("Catalogs/css-named-color/manifest.json")))
        guard case .object(let m) = manifest, case .number(let n)? = m["entryCount"] else { Issue.record(); return }
        #expect(Int(n) == css.entries.count)
    }

    @Test func referencesResolveOnlyAgainstTheirEdition() throws {
        let table = try ColorResolver.resolve(exampleRequest("css-table"), in: cssContext)
        guard case .table(let rows, _, _) = table.content else { Issue.record(); return }
        #expect(rows.map(\.appearance.value?.hex) == ["#663399", "#4682B4", "#808080", "#808080", nil])
        #expect(rows[0].text(.resolution) == "catalogue definition" && rows[4].text(.resolution) == "unavailable")
        // gray and grey: equal values, two identities.
        #expect(rows[2].swatch.id != rows[3].swatch.id)
        #expect(table.diagnostics.contains { $0.code == .catalogEditionMismatch && $0.severity == .warning })
        // Without the catalogue every reference is unavailable.
        let unbound = try ColorContext.decode(exampleJSON("context.json"), ignoring: ["note"])
        guard case .table(let bare, _, _) = try ColorResolver.resolve(exampleRequest("css-table"), in: unbound).content else { Issue.record(); return }
        #expect(bare.allSatisfy { $0.appearance == .unavailable })
    }

    @Test func catalogueDefinitionsAreMeasured() throws {
        guard case .contrastMatrix(let pairs, _, _, _, _) = try ColorResolver.resolve(exampleRequest("css-contrast"), in: cssContext).content else { Issue.record(); return }
        #expect(pairs.flatMap { $0 }.allSatisfy { $0.ratio != nil })
    }

    @Test func failures() throws {
        let unknown = try context(#"{"swatches": [{"id": "x", "catalogRef": {"namespace": "css-named-color", "edition": "css-color-4", "entryID": "notacolor"}, "resolution": "unavailable"}]}"#).binding([css])
        expectError(.unknownCatalogEntry) {
            _ = try ColorResolver.resolve(request("color-swatch", input: #"{"kind": "swatch", "swatch": "x"}"#), in: unknown)
        }
        expectError(.duplicateID) { _ = try cssContext.binding([css]) }
        expectError(.missingProvenance) {
            _ = try ColorCatalog.decode(JSONValue.parse(Data(#"{"namespace": "n", "edition": "1", "entryKind": "definition", "lock": {"sources": [{"name": "x", "version": "latest", "integrity": "sha256:0"}]}, "rights": {"disposition": "admitted", "license": "x"}, "entries": []}"#.utf8)))
        }
        expectError(.rightsNotAdmitted) {
            _ = try ColorCatalog.decode(JSONValue.parse(Data(##"{"namespace": "n", "edition": "1", "entryKind": "preview", "lock": {"sources": [{"name": "x", "version": "1", "integrity": "sha256:0"}]}, "rights": {"disposition": "referenceOnly", "license": "x"}, "entries": [{"entryID": "a", "hex": "#000000"}]}"##.utf8)))
        }
    }

    @Test func previewCatalogueIsDrawnAsPreview() throws {
        let vendor = try ColorCatalog.decode(JSONValue.parse(Data(##"{"namespace": "fictional-ink", "edition": "2026", "entryKind": "preview", "lock": {"sources": [{"name": "local", "version": "1", "integrity": "sha256:00"}]}, "rights": {"disposition": "admitted", "license": "author-owned"}, "entries": [{"entryID": "101-C", "hex": "#B03A2E"}, {"entryID": "102-C"}]}"##.utf8)))
        let ctx = try context(#"{"swatches": [{"id": "a", "catalogRef": {"namespace": "fictional-ink", "edition": "2026", "entryID": "101-C"}, "resolution": "unavailable"}, {"id": "b", "catalogRef": {"namespace": "fictional-ink", "edition": "2026", "entryID": "102-C"}, "resolution": "unavailable"}]}"#).binding([vendor])
        guard case .palette(let entries, _, _, _) = try ColorResolver.resolve(request("color-palette", input: #"{"kind": "palette", "swatches": ["a", "b"]}"#), in: ctx).content else { Issue.record(); return }
        #expect(entries[0].appearance == .preview(try SRGBCodec.encode(SRGBCodec.color(hex: "#B03A2E"))) && entries[1].appearance == .unavailable)
    }
}

@Suite struct DTCGImportExport {
    @Test func resolverBecomesModes() throws {
        let c = harbour.context
        #expect(c.roleModes.map(\.id) == ["dark", "light"])
        let light = c.mode("light")!, dark = c.mode("dark")!
        #expect(light.bindings["primary"] == .swatch("color.harbour.500") && light.bindings["outline"] == .alias("onSurface"))
        #expect(dark.bindings["surface"] == .swatch("role.surface@dark") && dark.bindings["outline"] == .swatch("color.sand.700"))
        #expect(try SRGBCodec.encode(SRGBCodec.color(hex: "#1F5287")).hex == SRGBCodec.encode(c.swatch("color.harbour.500")!.value.literal!).hex)
        #expect(harbour.diagnostics.contains { $0.code == .unsupportedToken && $0.message.contains("space.gutter") })
    }

    @Test func tokenDocumentFailures() {
        func tokens(_ s: String) throws { _ = try DTCG.swatches(from: JSONValue.parse(Data(s.utf8))) }
        expectError(.unsupportedColorSpace) { try tokens(#"{"a": {"$type": "color", "$value": {"colorSpace": "display-p3", "components": [1, 0, 0]}}}"#) }
        expectError(.unsupportedToken) { try tokens(#"{"a": {"$type": "color", "$value": {"colorSpace": "srgb", "components": [1, 0, 0], "alpha": 0.5}}}"#) }
        expectError(.unsupportedToken) { try tokens(#"{"a": {"$type": "color", "$value": {"colorSpace": "srgb", "components": ["none", 0, 0]}}}"#) }
        expectError(.sourceMismatch) { try tokens(##"{"a": {"$type": "color", "$value": {"colorSpace": "srgb", "components": [1, 0, 0], "hex": "#FE0000"}}}"##) }
        expectError(.aliasCycle) { try tokens(#"{"c": {"$type": "color", "a": {"$value": "{c.b}"}, "b": {"$value": "{c.a}"}}}"#) }
        expectError(.unknownSwatch) { try tokens(#"{"c": {"$type": "color", "a": {"$value": "{c.missing}"}}}"#) }
        expectError(.invalidValue) { try tokens(#"{"c": {"a": {"$type": "dimension", "$value": {"value": 1, "unit": "px"}}, "b": {"$type": "color", "$value": "{c.a}"}}}"#) }
    }

    @Test func aliasTokensKeepTheirSource() throws {
        let (swatches, skipped) = try DTCG.swatches(from: JSONValue.parse(Data(#"{"c": {"$type": "color", "a": {"$value": {"colorSpace": "srgb", "components": [0.2, 0.4, 0.6]}}, "b": {"$value": "{c.a}"}}, "n": {"$type": "number", "$value": 2}}"#.utf8)))
        #expect(swatches.map(\.id) == ["c.a", "c.b"] && skipped == ["n"])
        #expect(swatches[1].source?.text == "{c.a}" && swatches[1].value == swatches[0].value)
    }

    @Test func exportRoundTripsExactly() throws {
        let (document, notes) = try DTCG.export(catalog.context)
        #expect(notes.allSatisfy { $0.code == .unavailablePreview })
        let text = document.serialized()
        #expect(try DTCG.export(catalog.context).document.serialized() == text, "export is deterministic")
        let reparsed = try JSONValue.parse(Data(text.utf8))
        // The swatch set inside the resolver.
        guard case .object(let root) = reparsed, case .object(let sets)? = root["sets"], case .object(let set)? = sets["swatches"],
              case .array(let sources)? = set["sources"] else { Issue.record(); return }
        let back = try DTCG.swatches(from: sources[0]).swatches
        for s in back {
            let original = catalog.context.swatch(s.id)!
            let a = try SRGBCodec.encode(s.value.literal!)
            switch original.value {
            case .color(let c):
                #expect(ColorDifference.deltaEOK(c, s.value.literal!) < 1e-12, "\(s.id)")
            case .reference(_, let preview?):
                #expect(a.hex == (try SRGBCodec.encode(preview)).hex)
            case .reference(_, nil):
                Issue.record("\(s.id) has no colour and must not be exported")
            }
        }
        // Modes come back with the same bindings for every schema in one pass.
        for schema in catalog.context.roleSchemas {
            let modes = catalog.context.roleModes.filter { $0.schemaID == schema.id }
            guard !modes.isEmpty else { continue }
            let only = try ColorContext(swatches: catalog.context.swatches, roleSchemas: [schema], roleModes: modes)
            let imported = try DTCG.importResolver(JSONValue.parse(Data(DTCG.export(only).document.serialized().utf8)), modifier: "mode", roleGroup: "role", schema: schema)
            for m in modes {
                let exportedBindings = m.bindings.filter { _, b in
                    if case .swatch(let id) = b, case .reference(_, nil) = only.swatch(id)!.value { return false }
                    return true
                }
                #expect(imported.context.mode(m.id)!.bindings == exportedBindings, "\(m.id)")
            }
        }
    }
}

@Suite struct CG04Examples {
    static let ids = ["css-table", "css-palette", "css-contrast", "dtcg-theme-matrix", "dtcg-role-board"]

    @Test(arguments: ids)
    func goldenSVG(_ id: String) throws {
        let svg = try SVGRenderer().render(exampleScene(id))
        let dir = goldenDirectory.appendingPathComponent("CG04")
        let url = dir.appendingPathComponent("\(id).svg")
        if ProcessInfo.processInfo.environment["UPDATE_GOLDEN"] == "1" {
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try Data(svg.utf8).write(to: url)
            return
        }
        #expect(svg == (try String(contentsOf: url, encoding: .utf8)), "\(id) differs from its golden")
    }
}
