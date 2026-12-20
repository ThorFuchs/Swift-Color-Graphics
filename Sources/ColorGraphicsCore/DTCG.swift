// SPDX-License-Identifier: Apache-2.0
import ColorKit
import Foundation

// CG04: bounded DTCG 2025.10 import and export of colour tokens and modes.

/// A bounded adapter for Design Tokens Community Group format 2025.10
/// (Format, Color and Resolver modules; a Community Group report, not a
/// W3C Recommendation, and no conformance claim).
///
/// Supported: groups with `$type`, colour tokens whose `$value` is
/// `{colorSpace: "srgb", components: [r, g, b], alpha?: 1, hex?}`, curly
/// aliases `{group.token}` with cycle and depth checks, and resolver
/// documents with inline `sets`, `modifiers` and `resolutionOrder`.
/// Rejected rather than approximated: other colour spaces, `none`
/// components, translucent colours, JSON-pointer `$ref` values, external
/// sources. Tokens of other types are skipped and counted.
public enum DTCG {
    public static let formatVersion = "2025.10"
    /// The `$extensions` key this engine writes and reads.
    public static let extensionKey = "org.thorfuchs.color-graphics"

    /// The result of an import with what was skipped.
    public struct Import: Sendable {
        public var context: ColorContext
        public var diagnostics: [ColorDiagnostic]
    }

    // MARK: Tokens

    struct RawToken {
        var type: String?
        var value: JSONReader
        var description: String?
        var extensions: JSONReader?
    }

    /// Flattens groups to dotted token paths; `$type` is inherited from the nearest group.
    static func flatten(_ r: JSONReader, prefix: String, inherited: String?, into out: inout [String: RawToken]) throws(ColorGraphicsError) {
        guard case .object(let fields) = r.value else { throw r.fail(.invalidValue, "expected a token or group") }
        if fields["$value"] != nil {
            let o = try r.object(allowed: ["$value", "$type", "$description", "$extensions", "$deprecated"])
            guard !prefix.isEmpty else { throw r.fail(.invalidValue, "the document root is a group, not a token") }
            out[prefix] = RawToken(type: try o.optional("$type")?.string() ?? inherited, value: try o.required("$value"),
                                   description: try o.optional("$description")?.string(), extensions: o.optional("$extensions"))
            return
        }
        let o = try r.object(allowed: Set(fields.keys))
        if o.has("$ref") { throw r.fail(.unsupportedToken, "JSON-pointer $ref is not supported; use curly aliases") }
        let type = try o.optional("$type")?.string() ?? inherited
        for key in fields.keys.sorted() {
            if key.hasPrefix("$") {
                guard ["$type", "$description", "$extensions", "$deprecated", "$schema"].contains(key) else {
                    throw ColorGraphicsError(.unsupportedToken, at: "\(r.path)/\(key)", "group property \(key) is not supported")
                }
                continue
            }
            guard !key.contains("."), !key.contains("{"), !key.contains("}") else {
                throw ColorGraphicsError(.invalidValue, at: "\(r.path)/\(key)", "token names contain no '.', '{' or '}'")
            }
            try flatten(try o.required(key), prefix: prefix.isEmpty ? key : "\(prefix).\(key)", inherited: type, into: &out)
        }
    }

    static func aliasTarget(_ r: JSONReader) -> String? {
        guard case .string(let s) = r.value, s.hasPrefix("{"), s.hasSuffix("}"), s.count > 2 else { return nil }
        return String(s.dropFirst().dropLast())
    }

    /// A literal sRGB colour value and its hex text.
    static func literal(_ r: JSONReader) throws(ColorGraphicsError) -> (Color, String?) {
        let o = try r.object(allowed: ["colorSpace", "components", "alpha", "hex"])
        let space = try o.required("colorSpace").string()
        guard space == "srgb" else {
            throw ColorGraphicsError(.unsupportedColorSpace, at: "\(r.path)/colorSpace", "colour space \"\(space)\" is not admitted; only srgb")
        }
        if let a = o.optional("alpha"), try a.number() != 1 {
            throw a.fail(.unsupportedToken, "a translucent colour is paint, not a swatch; alpha must be 1")
        }
        var components: [Double] = []
        for c in try o.required("components").array(maximum: 4) {
            guard case .number = c.value else { throw c.fail(.unsupportedToken, "components are numbers; \"none\" is not supported") }
            components.append(try c.number())
        }
        let color = try SRGBCodec.color(components: components, at: "\(r.path)/components")
        var hex: String?
        if let h = o.optional("hex") {
            hex = try h.string()
            guard try SRGBCodec.encode(SRGBCodec.color(hex: hex!, at: h.path)).bytes == SRGBCodec.encode(color).bytes else {
                throw h.fail(.sourceMismatch, "hex \(hex!) does not encode the components")
            }
        }
        return (color, hex)
    }

    /// The colour a token path finally stands for, following aliases.
    static func resolve(_ path: String, in tokens: [String: RawToken], at origin: String) throws(ColorGraphicsError) -> (color: Color, hex: String?, target: String) {
        var current = path
        var visited: [String] = []
        while true {
            guard let token = tokens[current] else {
                throw ColorGraphicsError(.unknownSwatch, at: origin, "alias {\(visited.last ?? path)} names no token \"\(current)\"")
            }
            guard token.type == "color" else {
                throw ColorGraphicsError(.invalidValue, at: origin, "\(current) is \(token.type ?? "untyped"), not a colour")
            }
            if let next = aliasTarget(token.value) {
                visited.append(current)
                if visited.contains(next) {
                    throw ColorGraphicsError(.aliasCycle, at: origin, "alias cycle " + (visited + [next]).joined(separator: " → "))
                }
                guard visited.count <= ColorGraphicsLimits.maximumAliasDepth else {
                    throw ColorGraphicsError(.aliasDepthExceeded, at: origin, "alias chain longer than \(ColorGraphicsLimits.maximumAliasDepth)")
                }
                current = next
                continue
            }
            let (color, hex) = try literal(token.value)
            return (color, hex, current)
        }
    }

    static func swatch(_ id: String, _ token: RawToken, color: Color, hex: String?, aliasOf: String?) -> Swatch {
        let source: SourceRecord
        if let aliasOf {
            source = SourceRecord(kind: "dtcg", encoding: "alias", text: "{\(aliasOf)}")
        } else {
            source = SourceRecord(kind: "dtcg", encoding: hex == nil ? nil : "hex-srgb", text: hex)
        }
        return Swatch(id: id, name: token.description, value: .color(color), source: source)
    }

    /// The colour tokens of a token document as swatches, IDs = dotted
    /// paths in sorted order. An alias token becomes its own swatch with
    /// the target's colour and the alias recorded as its source.
    public static func swatches(from document: JSONValue) throws(ColorGraphicsError) -> (swatches: [Swatch], skipped: [String]) {
        var tokens: [String: RawToken] = [:]
        try flatten(JSONReader(document, at: ""), prefix: "", inherited: nil, into: &tokens)
        return try swatches(tokens)
    }

    static func swatches(_ tokens: [String: RawToken]) throws(ColorGraphicsError) -> (swatches: [Swatch], skipped: [String]) {
        var out: [Swatch] = []
        var skipped: [String] = []
        for path in tokens.keys.sorted() {
            let token = tokens[path]!
            guard token.type == "color" else { skipped.append(path); continue }
            let r = try resolve(path, in: tokens, at: token.value.path)
            out.append(swatch(path, token, color: r.color, hex: r.hex, aliasOf: aliasTarget(token.value)))
        }
        return (out, skipped)
    }

    // MARK: Resolver

    /// Merges the resolver's sets and modifier contexts in `resolutionOrder`.
    static func merge(_ resolver: JSONReader, choices: [String: String]) throws(ColorGraphicsError) -> [String: RawToken] {
        let o = try resolver.object(allowed: ["$schema", "version", "name", "description", "sets", "modifiers", "resolutionOrder"])
        if let v = o.optional("version"), try v.string() != formatVersion {
            throw v.fail(.unsupportedSchemaVersion, "resolver version \(try v.string()) is not \(formatVersion)")
        }
        var merged: [String: RawToken] = [:]
        for item in try o.required("resolutionOrder").array(maximum: 64) {
            let io = try item.object(allowed: ["$ref"])
            let ref = try io.required("$ref").string()
            let parts = ref.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            guard parts.count == 3, parts[0] == "#", ["sets", "modifiers"].contains(parts[1]) else {
                throw ColorGraphicsError(.unsupportedToken, at: "\(item.path)/$ref", "only local #/sets/… and #/modifiers/… references")
            }
            guard let group = o.optional(parts[1]), let entry = try group.object(allowed: Set(try group.map().map(\.key))).optional(parts[2]) else {
                throw ColorGraphicsError(.unknownSwatch, at: "\(item.path)/$ref", "\(ref) is not declared")
            }
            let sources: [JSONReader]
            if parts[1] == "sets" {
                sources = try entry.object(allowed: ["sources", "description"]).required("sources").array(maximum: 64)
            } else {
                let mo = try entry.object(allowed: ["contexts", "default", "description"])
                let contexts = try mo.required("contexts")
                let names = try contexts.map().map(\.key)
                let fallback = try mo.optional("default")?.string()
                guard let chosen = choices[parts[2]] ?? fallback else {
                    throw ColorGraphicsError(.missingField, at: entry.path, "modifier \(parts[2]) has no default and no context was chosen")
                }
                guard names.contains(chosen) else {
                    throw ColorGraphicsError(.unknownMode, at: entry.path, "modifier \(parts[2]) has no context \"\(chosen)\"")
                }
                sources = try contexts.object(allowed: Set(names)).required(chosen).array(maximum: 64)
            }
            for source in sources {
                guard case .object(let f) = source.value, f["$ref"] == nil else {
                    throw source.fail(.unsupportedToken, "sources are inline token documents; external files are bound by the host")
                }
                var tokens: [String: RawToken] = [:]
                try flatten(source, prefix: "", inherited: nil, into: &tokens)
                for (path, token) in tokens {
                    if let existing = merged[path], existing.type != token.type {
                        throw ColorGraphicsError(.invalidValue, at: token.value.path, "\(path) changes type from \(existing.type ?? "none") to \(token.type ?? "none")")
                    }
                    merged[path] = token
                }
            }
        }
        return merged
    }

    /// The contexts of a modifier, sorted.
    static func contexts(of modifier: String, in resolver: JSONReader) throws(ColorGraphicsError) -> [String] {
        guard case .object(let root) = resolver.value, case .object(let mods)? = root["modifiers"], case .object(let m)? = mods[modifier],
              case .object(let ctx)? = m["contexts"] else {
            throw ColorGraphicsError(.unknownMode, at: "/modifiers", "the resolver has no modifier \"\(modifier)\"")
        }
        return ctx.keys.sorted()
    }

    /// Imports a resolver document: one role mode of `schema` per context of
    /// `modifier`. Tokens under `roleGroup` bind roles (`roleGroup.primary`
    /// binds `primary`); an alias to another role becomes a role alias,
    /// an alias to any other token binds that token's swatch. All other
    /// colour tokens become swatches, shared when equal in every context
    /// and `path@context` otherwise.
    public static func importResolver(_ document: JSONValue, modifier: String, roleGroup: String, schema: RoleSchema) throws(ColorGraphicsError) -> Import {
        let resolver = JSONReader(document, at: "")
        let contexts = try contexts(of: modifier, in: resolver)
        var perContext: [(String, [String: RawToken])] = []
        for c in contexts { perContext.append((c, try merge(resolver, choices: [modifier: c]))) }
        let prefix = roleGroup + "."
        var diagnostics: [ColorDiagnostic] = []

        // Non-role colour tokens: resolved colour per context.
        var values: [String: [String: (Color, String?, String?)]] = [:]
        var skipped = Set<String>()
        for (c, tokens) in perContext {
            for path in tokens.keys.sorted() where !path.hasPrefix(prefix) {
                let token = tokens[path]!
                guard token.type == "color" else { skipped.insert(path); continue }
                let r = try resolve(path, in: tokens, at: token.value.path)
                values[path, default: [:]][c] = (r.color, r.hex, aliasTarget(token.value))
            }
        }
        func shared(_ path: String) -> Bool {
            let v = values[path]!
            guard v.count == contexts.count, let first = v[contexts[0]] else { return false }
            return contexts.allSatisfy { v[$0].map { ColorDifference.deltaEOK($0.0, first.0) == 0 && $0.2 == first.2 } ?? false }
        }
        var swatches: [Swatch] = []
        func id(_ path: String, _ c: String) -> String { shared(path) ? path : "\(path)@\(c)" }
        for path in values.keys.sorted() {
            if shared(path) {
                let (color, hex, alias) = values[path]![contexts[0]]!
                swatches.append(swatch(path, perContext[0].1[path]!, color: color, hex: hex, aliasOf: alias))
            } else {
                for (c, tokens) in perContext {
                    guard let (color, hex, alias) = values[path]?[c] else { continue }
                    swatches.append(swatch("\(path)@\(c)", tokens[path]!, color: color, hex: hex, aliasOf: alias))
                }
            }
        }

        var modes: [RoleMode] = []
        for (c, tokens) in perContext {
            var bindings: [String: RoleBinding] = [:]
            for path in tokens.keys.sorted() where path.hasPrefix(prefix) {
                let token = tokens[path]!
                let role = String(path.dropFirst(prefix.count))
                guard token.type == "color" else {
                    throw ColorGraphicsError(.invalidValue, at: token.value.path, "role token \(path) is not a colour")
                }
                if let target = aliasTarget(token.value) {
                    if target.hasPrefix(prefix) {
                        bindings[role] = .alias(String(target.dropFirst(prefix.count)))
                    } else {
                        guard values[target]?[c] != nil else {
                            throw ColorGraphicsError(.unknownSwatch, at: token.value.path, "alias {\(target)} names no colour token")
                        }
                        bindings[role] = .swatch(id(target, c))
                    }
                } else {
                    let (color, hex) = try literal(token.value)
                    let sid = "\(path)@\(c)"
                    swatches.append(swatch(sid, token, color: color, hex: hex, aliasOf: nil))
                    bindings[role] = .swatch(sid)
                }
            }
            modes.append(RoleMode(id: c, schemaID: schema.id, schemaVersion: schema.version, bindings: bindings))
        }
        if !skipped.isEmpty {
            diagnostics.append(ColorDiagnostic(.note, .unsupportedToken, at: "/sets",
                                               "\(skipped.count) non-colour tokens skipped: " + skipped.sorted().prefix(8).joined(separator: ", ")))
        }
        return Import(context: try ColorContext(swatches: swatches, roleSchemas: [schema], roleModes: modes), diagnostics: diagnostics)
    }

    // MARK: Export

    /// Components snap to exact 8-bit fractions when the XYZ round trip
    /// left only floating-point noise (0.9999999999999999 → 1), so exported
    /// 8-bit colours are written exactly; any other value is kept as is.
    static func colorValue(_ v: SRGBValue) -> JSONValue {
        let components = v.components.map { c -> JSONValue in
            let k = (c * 255).rounded()
            return .number(abs(c * 255 - k) < 1e-9 ? k / 255 : c)
        }
        return .object(["colorSpace": .string("srgb"), "components": .array(components), "hex": .string(v.hex)])
    }

    static func insert(_ value: JSONValue, at path: [String], into root: inout [String: JSONValue], fullPath: String) throws(ColorGraphicsError) {
        let key = path[0]
        if path.count == 1 {
            guard root[key] == nil else { throw ColorGraphicsError(.duplicateID, at: "/swatches", "\(fullPath) is both a token and a group") }
            root[key] = value
            return
        }
        var child: [String: JSONValue]
        switch root[key] {
        case nil: child = [:]
        case .object(let o)? where o["$value"] == nil: child = o
        default: throw ColorGraphicsError(.duplicateID, at: "/swatches", "\(fullPath) is both a token and a group")
        }
        try insert(value, at: Array(path.dropFirst()), into: &child, fullPath: fullPath)
        root[key] = .object(child)
    }

    /// Exports swatches as colour tokens (dotted IDs become groups) and, when
    /// the context has modes, a resolver document with modifier `mode` and
    /// one context per role mode, role tokens under `roleGroup`. A
    /// catalogue reference is exported with its identity in `$extensions`;
    /// one without a colour cannot be a colour token and is skipped.
    public static func export(_ context: ColorContext, roleGroup: String = "role") throws(ColorGraphicsError) -> (document: JSONValue, diagnostics: [ColorDiagnostic]) {
        var tokens: [String: JSONValue] = [:]
        var notes: [ColorDiagnostic] = []
        var exported = Set<String>()
        for (i, s) in context.swatches.enumerated() {
            var token: [String: JSONValue] = ["$type": .string("color")]
            if let name = s.name { token["$description"] = .string(name) }
            switch s.value {
            case .color(let c):
                token["$value"] = colorValue(try SRGBCodec.encode(c, at: "/swatches/\(i)"))
            case .reference(let ref, let preview):
                var ext: [String: JSONValue] = ["namespace": .string(ref.namespace), "edition": .string(ref.edition), "entryID": .string(ref.entryID)]
                if let cond = ref.conditions { ext["conditions"] = .string(cond) }
                let color: Color?
                if let preview {
                    color = preview
                } else if let cat = context.catalog(ref.namespace, edition: ref.edition), let e = cat.entry(ref.entryID), cat.entryKind == .definition {
                    color = e.color
                } else {
                    color = nil
                }
                guard let color else {
                    notes.append(ColorDiagnostic(.note, .unavailablePreview, at: "/swatches/\(i)", "\(s.id) has no colour and is not exported"))
                    continue
                }
                token["$value"] = colorValue(try SRGBCodec.encode(color))
                token["$extensions"] = .object([extensionKey: .object(["catalogRef": .object(ext),
                                                                       "resolution": .string(preview == nil ? "catalogue" : "preview")])])
            }
            guard !s.id.contains("{"), !s.id.contains("}"), !s.id.split(separator: ".", omittingEmptySubsequences: false).contains("") else {
                throw ColorGraphicsError(.invalidValue, at: "/swatches/\(i)/id", "\(s.id) is not a valid token path")
            }
            try insert(.object(token), at: s.id.split(separator: ".").map(String.init), into: &tokens, fullPath: s.id)
            exported.insert(s.id)
        }
        guard !context.roleModes.isEmpty else { return (.object(tokens), notes) }
        var contexts: [String: JSONValue] = [:]
        for mode in context.roleModes {
            var roles: [String: JSONValue] = [:]
            for (role, binding) in mode.bindings {
                let target: String
                switch binding {
                case .swatch(let id):
                    guard exported.contains(id) else {
                        notes.append(ColorDiagnostic(.note, .unavailablePreview, at: "/roleModes/\(mode.id)/bindings/\(role)",
                                                     "\(role) is bound to \(id), which has no colour; the role is left unassigned"))
                        continue
                    }
                    target = id
                case .alias(let r): target = "\(roleGroup).\(r)"
                }
                roles[role] = .object(["$type": .string("color"), "$value": .string("{\(target)}")])
            }
            contexts[mode.id] = .array([.object([roleGroup: .object(roles)])])
        }
        let resolver: JSONValue = .object([
            "version": .string(formatVersion),
            "sets": .object(["swatches": .object(["sources": .array([.object(tokens)])])]),
            "modifiers": .object(["mode": .object(["contexts": .object(contexts), "default": .string(context.roleModes[0].id)])]),
            "resolutionOrder": .array([.object(["$ref": .string("#/sets/swatches")]), .object(["$ref": .string("#/modifiers/mode")])]),
        ])
        return (resolver, notes)
    }
}

extension JSONValue {
    /// Deterministic JSON text: sorted keys, two-space indent, shortest
    /// round-trip numbers (integers without a fraction).
    public func serialized(indent: String = "") -> String {
        switch self {
        case .null: return "null"
        case .bool(let b): return b ? "true" : "false"
        case .number(let n):
            if n == n.rounded(), abs(n) < 1e15 { return String(Int64(n)) }
            return "\(n)"
        case .string(let s):
            var out = "\""
            for u in s.unicodeScalars {
                switch u {
                case "\"": out += "\\\""
                case "\\": out += "\\\\"
                case "\n": out += "\\n"
                case "\r": out += "\\r"
                case "\t": out += "\\t"
                default:
                    if u.value < 0x20 { out += String(format: "\\u%04x", u.value) } else { out.unicodeScalars.append(u) }
                }
            }
            return out + "\""
        case .array(let items):
            if items.isEmpty { return "[]" }
            let inner = indent + "  "
            return "[\n" + items.map { inner + $0.serialized(indent: inner) }.joined(separator: ",\n") + "\n\(indent)]"
        case .object(let fields):
            if fields.isEmpty { return "{}" }
            let inner = indent + "  "
            return "{\n" + fields.keys.sorted().map { inner + JSONValue.string($0).serialized() + ": " + fields[$0]!.serialized(indent: inner) }
                .joined(separator: ",\n") + "\n\(indent)}"
        }
    }
}
