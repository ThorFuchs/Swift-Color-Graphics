// SPDX-License-Identifier: Apache-2.0
import ColorKit
import Foundation

// Strict JSON decoding of the wire format in Design/Declarations.md.
// Unknown fields and enum values are errors, nothing is defaulted silently.

extension ColorRequest {
    /// Decodes a request. Unknown fields, profiles of later waves and
    /// mismatched input kinds are errors.
    public static func decode(_ json: JSONValue) throws(ColorGraphicsError) -> ColorRequest {
        let o = try JSONReader(json, at: "").object(allowed: ["schemaVersion", "profile", "input", "frame", "parameters"])
        let version = try o.required("schemaVersion").integer()
        guard version == schemaVersion else {
            throw ColorGraphicsError(.unsupportedSchemaVersion, at: "/schemaVersion", "schema version \(version) is not supported (expected \(schemaVersion))")
        }
        let name = try o.required("profile").string()
        guard let profile = ColorProfile(rawValue: name) else {
            if let wave = ColorProfile.planned[name] {
                throw ColorGraphicsError(.plannedProfile, at: "/profile", "profile \(name) is catalogued for wave \(wave) and not implemented yet")
            }
            throw ColorGraphicsError(.unknownProfile, at: "/profile", "unknown profile \"\(name)\"")
        }
        let input = try decodeInput(o.required("input"), profile: profile)
        let frame = try decodeFrame(o.required("frame"))
        let parameters = try decodeParameters(o.optional("parameters") ?? JSONReader(.object([:]), at: "/parameters"),
                                              profile: profile, input: input)
        return try ColorRequest(profile: profile, input: input, frame: frame, parameters: parameters)
    }

    public static func decode(_ data: Data) throws(ColorGraphicsError) -> ColorRequest {
        try decode(JSONValue.parse(data))
    }

    static func decodeFrame(_ r: JSONReader) throws(ColorGraphicsError) -> ColorFrame {
        let o = try r.object(allowed: ["width", "height", "unit", "padding"])
        return try ColorFrame(width: o.required("width").number(), height: o.required("height").number(),
                              unit: o.optional("unit")?.enumeration(ColorFrame.Unit.self) ?? .pt,
                              padding: o.optional("padding")?.number() ?? 24)
    }

    static func decodeInput(_ r: JSONReader, profile: ColorProfile) throws(ColorGraphicsError) -> ColorInput {
        guard case .object(let fields) = r.value, case .string(let kind)? = fields["kind"] else {
            throw r.fail(.missingField, "input needs a \"kind\"")
        }
        guard kind == profile.inputKind else {
            throw ColorGraphicsError(.inputKindMismatch, at: "/input/kind", "profile \(profile.rawValue) reads \(profile.inputKind), not \(kind)")
        }
        switch kind {
        case "swatch":
            let o = try r.object(allowed: ["kind", "swatch"])
            return .swatch(try o.required("swatch").identifier())
        case "palette":
            let o = try r.object(allowed: ["kind", "swatches", "groups"])
            var groups: [PaletteGroup] = []
            for g in try o.optional("groups")?.array() ?? [] {
                let go = try g.object(allowed: ["id", "label", "swatches"])
                groups.append(PaletteGroup(id: try go.required("id").identifier(), label: try go.required("label").string(),
                                           swatches: try identifiers(go.required("swatches"))))
            }
            return .palette(swatches: try identifiers(o.required("swatches")), groups: groups)
        case "colorTable":
            let o = try r.object(allowed: ["kind", "swatches"])
            return .colorTable(swatches: try identifiers(o.required("swatches")))
        case "roleBoard":
            let o = try r.object(allowed: ["kind", "schemaID", "modeID"])
            return .roleBoard(schemaID: try o.required("schemaID").identifier(), modeID: try o.required("modeID").identifier())
        case "colorProportion", "gradient", "grid", "toneScale", "hueWheel", "hueSpectrum", "imagePalette", "contrastMatrix", "visionPreview":
            return try decodePathInput(r, kind: kind)
        default:
            let o = try r.object(allowed: ["kind", "schemaID", "modeIDs"])
            let modes = try o.required("modeIDs")
            guard case .array(let items) = modes.value, items.count <= ColorGraphicsLimits.maximumModes else {
                throw modes.fail(.limitExceeded, "a theme matrix holds 1 to \(ColorGraphicsLimits.maximumModes) modes")
            }
            return .themeMatrix(schemaID: try o.required("schemaID").identifier(), modeIDs: try identifiers(modes))
        }
    }

    static func identifiers(_ r: JSONReader) throws(ColorGraphicsError) -> [String] {
        var ids: [String] = []
        for item in try r.array() { ids.append(try item.identifier()) }
        guard !ids.isEmpty else { throw r.fail(.invalidValue, "expected at least one entry") }
        return ids
    }

    static func enumerations<E: RawRepresentable & Hashable>(_ r: JSONReader, _ type: E.Type) throws(ColorGraphicsError) -> [E] where E.RawValue == String {
        var values: [E] = []
        for item in try r.array() {
            let e = try item.enumeration(type)
            guard !values.contains(e) else { throw item.fail(.invalidValue, "\"\(e.rawValue)\" is listed twice") }
            values.append(e)
        }
        return values
    }

    static func decodeParameters(_ r: JSONReader, profile: ColorProfile, input: ColorInput) throws(ColorGraphicsError) -> ColorParameters {
        switch profile {
        case .swatch:
            let o = try r.object(allowed: ["labelFields", "chipShape"])
            return .swatch(labels: try labels(o.optional("labelFields"), allowed: swatchLabels, default: [.name, .hex]),
                           chipShape: try o.optional("chipShape")?.enumeration(ChipShape.self) ?? .rectangle)
        case .palette:
            let o = try r.object(allowed: ["layout", "labelFields"])
            var fallback = PaletteLayout.strip
            if case .palette(_, let groups) = input, !groups.isEmpty { fallback = .groups }
            return .palette(layout: try o.optional("layout")?.enumeration(PaletteLayout.self) ?? fallback,
                            labels: try labels(o.optional("labelFields"), allowed: swatchLabels, default: [.name, .hex]))
        case .table:
            let o = try r.object(allowed: ["columns", "pageSize"])
            let columns = try o.optional("columns").map { r throws(ColorGraphicsError) in try enumerations(r, TableColumn.self) } ?? [.name, .swatch, .hex]
            guard !columns.isEmpty else { throw ColorGraphicsError(.invalidValue, at: "/parameters/columns", "a table needs at least one column") }
            var pageSize: Int?
            if let p = o.optional("pageSize") {
                let n = try p.integer()
                guard n >= 1 else { throw p.fail(.invalidValue, "pageSize must be at least 1") }
                pageSize = n
            }
            return .table(columns: columns, pageSize: pageSize)
        case .roleBoard:
            let o = try r.object(allowed: ["missingPolicy", "groupOrder", "showPairs", "labelFields"])
            var order: [String]?
            if let g = o.optional("groupOrder") { order = try identifiers(g) }
            return .roleBoard(missingPolicy: try o.optional("missingPolicy")?.enumeration(MissingPolicy.self) ?? .strict,
                              groupOrder: order, showPairs: try o.optional("showPairs")?.bool() ?? false,
                              labels: try labels(o.optional("labelFields"), allowed: swatchLabels.union([.role]), default: [.role, .name, .hex]))
        case .proportionStrip, .gradientBar, .gradientSamples, .grid, .toneScale, .hueWheel, .hueSpectrum, .imagePalette, .contrastMatrix, .visionPreview:
            return try decodePathParameters(r, profile: profile)
        case .themeMatrix:
            let o = try r.object(allowed: ["missingPolicy", "labelFields"])
            return .themeMatrix(missingPolicy: try o.optional("missingPolicy")?.enumeration(MissingPolicy.self) ?? .strict,
                                labels: try labels(o.optional("labelFields"), allowed: swatchLabels.union([.role]), default: [.role, .name, .hex]))
        }
    }
}

extension ColorContext {
    /// Decodes swatches, role schemas and modes from a context document.
    /// Keys in `ignoring` (such as a fixture's specimen list) are skipped.
    public static func decode(_ json: JSONValue, ignoring: Set<String> = []) throws(ColorGraphicsError) -> ColorContext {
        let o = try JSONReader(json, at: "").object(allowed: Set(["swatches", "roleSchemas", "roleModes", "images", "catalogs"]).union(ignoring))
        var swatches: [Swatch] = []
        for s in try o.required("swatches").array(maximum: ColorGraphicsLimits.maximumSwatches) { swatches.append(try decodeSwatch(s)) }
        var schemas: [RoleSchema] = []
        for s in try o.optional("roleSchemas")?.array() ?? [] { schemas.append(try decodeSchema(s)) }
        var modes: [RoleMode] = []
        for m in try o.optional("roleModes")?.array() ?? [] { modes.append(try decodeMode(m)) }
        var images: [BoundImage] = []
        if !ignoring.contains("images") {
            for i in try o.optional("images")?.array(maximum: 64) ?? [] { images.append(try BoundImage.decode(i)) }
        }
        var catalogs: [ColorCatalog] = []
        for c in try o.optional("catalogs")?.array(maximum: 16) ?? [] { catalogs.append(try ColorCatalog.decode(c)) }
        return try ColorContext(swatches: swatches, roleSchemas: schemas, roleModes: modes, images: images, catalogs: catalogs)
    }

    static func decodeColor(_ r: JSONReader) throws(ColorGraphicsError) -> Color {
        let o = try r.object(allowed: ["space", "components"])
        let space = try o.required("space").string()
        guard space == "srgb" else {
            throw ColorGraphicsError(.unsupportedColorSpace, at: "\(r.path)/space", "colour space \"\(space)\" is not admitted; only srgb")
        }
        let c = try o.required("components")
        var components: [Double] = []
        for item in try c.array(maximum: 8) { components.append(try item.number()) }
        return try SRGBCodec.color(components: components, at: c.path)
    }

    static func decodeSwatch(_ r: JSONReader) throws(ColorGraphicsError) -> Swatch {
        let o = try r.object(allowed: ["id", "name", "color", "catalogRef", "resolution", "preview", "source"])
        let id = try o.required("id").identifier()
        var source: SourceRecord?
        if let s = o.optional("source") {
            let so = try s.object(allowed: ["kind", "encoding", "text", "note"])
            source = SourceRecord(kind: try so.required("kind").string(), encoding: try so.optional("encoding")?.string(),
                                  text: try so.optional("text")?.string(), note: try so.optional("note")?.string())
        }
        let value: SwatchValue
        switch (o.optional("color"), o.optional("catalogRef")) {
        case (let c?, nil):
            if o.has("resolution") || o.has("preview") {
                throw ColorGraphicsError(.invalidValue, at: "\(r.path)/resolution", "a literal colour has no resolution or preview")
            }
            let color = try decodeColor(c)
            if let source, source.encoding == "hex-srgb", let text = source.text {
                let literal = try SRGBCodec.color(hex: text, at: "\(r.path)/source/text")
                guard try SRGBCodec.encode(literal).bytes == SRGBCodec.encode(color).bytes,
                      ColorDifference.deltaEOK(literal, color) < 1e-6 else {
                    throw ColorGraphicsError(.sourceMismatch, at: "\(r.path)/source/text", "source \(text) does not encode the declared components")
                }
            }
            value = .color(color)
        case (nil, let ref?):
            let ro = try ref.object(allowed: ["namespace", "edition", "entryID", "conditions"])
            let catalogRef = CatalogRef(namespace: try ro.required("namespace").identifier(), edition: try ro.required("edition").identifier(),
                                        entryID: try ro.required("entryID").identifier(), conditions: try ro.optional("conditions")?.string())
            let resolution = try o.required("resolution").string()
            switch (resolution, o.optional("preview")) {
            case ("unavailable", nil): value = .reference(catalogRef, preview: nil)
            case ("preview", let p?): value = .reference(catalogRef, preview: try decodeColor(p))
            default:
                throw ColorGraphicsError(.invalidValue, at: "\(r.path)/resolution",
                                         "a reference is \"unavailable\" without a preview, or \"preview\" with one")
            }
        default:
            throw ColorGraphicsError(.invalidValue, at: r.path, "a swatch has exactly one of \"color\" and \"catalogRef\"")
        }
        return Swatch(id: id, name: try o.optional("name")?.string(), value: value, source: source)
    }

    /// Decodes one role schema document.
    public static func decodeRoleSchema(_ json: JSONValue) throws(ColorGraphicsError) -> RoleSchema {
        try decodeSchema(JSONReader(json, at: ""))
    }

    static func decodeSchema(_ r: JSONReader) throws(ColorGraphicsError) -> RoleSchema {
        let o = try r.object(allowed: ["id", "version", "authority", "roles", "pairs"])
        var roles: [RoleDefinition] = []
        for role in try o.required("roles").array() {
            let ro = try role.object(allowed: ["id", "label", "group", "required"])
            roles.append(RoleDefinition(id: try ro.required("id").identifier(), label: try ro.required("label").string(),
                                        group: try ro.optional("group")?.string(), required: try ro.required("required").bool()))
        }
        var pairs: [RolePair] = []
        for pair in try o.optional("pairs")?.array() ?? [] {
            let po = try pair.object(allowed: ["foreground", "background"])
            pairs.append(RolePair(foreground: try po.required("foreground").identifier(), background: try po.required("background").identifier()))
        }
        return RoleSchema(id: try o.required("id").identifier(), version: try o.required("version").integer(),
                          authority: try o.optional("authority")?.string(), roles: roles, pairs: pairs)
    }

    static func decodeMode(_ r: JSONReader) throws(ColorGraphicsError) -> RoleMode {
        let o = try r.object(allowed: ["id", "schemaID", "schemaVersion", "bindings"])
        var bindings: [String: RoleBinding] = [:]
        for (role, b) in try o.required("bindings").map() {
            let bo = try b.object(allowed: ["swatch", "aliasRole"])
            switch (bo.optional("swatch"), bo.optional("aliasRole")) {
            case (let s?, nil): bindings[role] = .swatch(try s.identifier())
            case (nil, let a?): bindings[role] = .alias(try a.identifier())
            default: throw b.fail(.invalidValue, "a binding has exactly one of \"swatch\" and \"aliasRole\"")
            }
        }
        return RoleMode(id: try o.required("id").identifier(), schemaID: try o.required("schemaID").identifier(),
                        schemaVersion: try o.required("schemaVersion").integer(), bindings: bindings)
    }
}

/// A specimen of the example catalogue: a request with its ID and tier.
public struct ColorSpecimen: Hashable, Sendable {
    public var id: String
    public var tier: String
    public var description: String
    /// The request as written; decode it with ``ColorRequest/decode(_:)-(JSONValue)``.
    public var request: JSONValue
}

/// The example catalogue envelope (`Examples/Catalog/R1/specimens.json`):
/// one shared context and many requests.
public struct ColorSpecimenCatalog: Sendable {
    public var context: ColorContext
    public var specimens: [ColorSpecimen]

    public static func decode(_ data: Data) throws(ColorGraphicsError) -> ColorSpecimenCatalog {
        let json = try JSONValue.parse(data)
        let context = try ColorContext.decode(json, ignoring: ["schemaVersion", "status", "note", "specimens"])
        var specimens: [ColorSpecimen] = []
        guard case .object(let root) = json, let list = root["specimens"] else {
            throw ColorGraphicsError(.missingField, at: "/specimens", "missing field \"specimens\"")
        }
        for s in try JSONReader(list, at: "/specimens").array() {
            guard case .object(let fields) = s.value else { throw s.fail(.invalidValue, "expected an object") }
            let o = JSONObject(fields: fields, path: s.path)
            specimens.append(ColorSpecimen(id: try o.required("id").identifier(), tier: try o.required("tier").string(),
                                           description: try o.optional("description")?.string() ?? "",
                                           request: try o.required("request").value))
        }
        return ColorSpecimenCatalog(context: context, specimens: specimens)
    }
}
