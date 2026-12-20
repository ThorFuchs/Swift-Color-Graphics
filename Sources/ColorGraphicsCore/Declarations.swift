// SPDX-License-Identifier: Apache-2.0
import ColorKit

/// Where a swatch's value came from. Kept verbatim; never rewritten.
public struct SourceRecord: Hashable, Sendable {
    /// Such as `author`.
    public var kind: String
    /// Such as `hex-srgb`.
    public var encoding: String?
    /// The literal the author wrote, such as `#1F5287`.
    public var text: String?
    public var note: String?

    public init(kind: String, encoding: String? = nil, text: String? = nil, note: String? = nil) {
        self.kind = kind
        self.encoding = encoding
        self.text = text
        self.note = note
    }
}

/// An exact entry of a named colour catalogue.
///
/// Namespace, edition and entry locate it; the swatch name is only display
/// text. A reference carries no colour of its own.
public struct CatalogRef: Hashable, Sendable {
    public var namespace: String
    public var edition: String
    public var entryID: String
    /// Material or process conditions, such as `coated`.
    public var conditions: String?

    public init(namespace: String, edition: String, entryID: String, conditions: String? = nil) {
        self.namespace = namespace
        self.edition = edition
        self.entryID = entryID
        self.conditions = conditions
    }
}

/// What a swatch holds.
public enum SwatchValue: Hashable, Sendable {
    /// A literal colour.
    case color(Color)
    /// A catalogue reference; `preview` is a separately supplied digital
    /// preview, nil when none is available.
    case reference(CatalogRef, preview: Color?)
}

extension SwatchValue {
    /// The literal colour, nil for a reference.
    public var literal: Color? {
        if case .color(let c) = self { return c }
        return nil
    }
}

/// A colour (or colour reference) with its own identity.
///
/// Two swatches with equal colours are still two swatches: identity is the
/// ID, never the value.
public struct Swatch: Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String?
    public var value: SwatchValue
    public var source: SourceRecord?

    public init(id: String, name: String? = nil, value: SwatchValue, source: SourceRecord? = nil) {
        self.id = id
        self.name = name
        self.value = value
        self.source = source
    }
}

/// One role of a role schema.
public struct RoleDefinition: Hashable, Sendable, Identifiable {
    public var id: String
    public var label: String
    public var group: String?
    public var required: Bool

    public init(id: String, label: String, group: String? = nil, required: Bool) {
        self.id = id
        self.label = label
        self.group = group
        self.required = required
    }
}

/// A foreground role meant to be read on a background role.
public struct RolePair: Hashable, Sendable {
    public var foreground: String
    public var background: String

    public init(foreground: String, background: String) {
        self.foreground = foreground
        self.background = background
    }
}

/// What named colours mean in a design system. Says nothing about values.
public struct RoleSchema: Hashable, Sendable, Identifiable {
    public var id: String
    public var version: Int
    public var authority: String?
    /// The roles in declaration order.
    public var roles: [RoleDefinition]
    public var pairs: [RolePair]

    public init(id: String, version: Int, authority: String? = nil, roles: [RoleDefinition], pairs: [RolePair] = []) {
        self.id = id
        self.version = version
        self.authority = authority
        self.roles = roles
        self.pairs = pairs
    }

    public func role(_ id: String) -> RoleDefinition? { roles.first { $0.id == id } }
}

/// How one role of a mode is bound.
public enum RoleBinding: Hashable, Sendable {
    /// To a swatch by ID.
    case swatch(String)
    /// To whatever another role of the same mode is bound to.
    case alias(String)
}

/// One theme or mode: explicit bindings of a schema's roles.
public struct RoleMode: Hashable, Sendable, Identifiable {
    public var id: String
    public var schemaID: String
    public var schemaVersion: Int
    /// Bindings by role ID. An absent role is unassigned, never defaulted.
    public var bindings: [String: RoleBinding]

    public init(id: String, schemaID: String, schemaVersion: Int, bindings: [String: RoleBinding]) {
        self.id = id
        self.schemaID = schemaID
        self.schemaVersion = schemaVersion
        self.bindings = bindings
    }
}

/// The caller-bound data a request refers to: swatches, role schemas and
/// modes. Offline and read-only; nothing is fetched.
public struct ColorContext: Hashable, Sendable {
    public private(set) var swatches: [Swatch]
    public private(set) var roleSchemas: [RoleSchema]
    public private(set) var roleModes: [RoleMode]
    /// Decoded RGBA8 images the host bound for analysis (CG03B).
    public private(set) var images: [BoundImage]
    /// Colour catalogues references resolve against (CG04).
    public private(set) var catalogs: [ColorCatalog]

    /// Validates identity and references. Duplicate IDs, unknown roles,
    /// swatches or schemas are errors.
    public init(swatches: [Swatch], roleSchemas: [RoleSchema] = [], roleModes: [RoleMode] = [], images: [BoundImage] = [],
                catalogs: [ColorCatalog] = []) throws(ColorGraphicsError) {
        guard swatches.count <= ColorGraphicsLimits.maximumSwatches else {
            throw ColorGraphicsError(.limitExceeded, at: "/swatches", "more than \(ColorGraphicsLimits.maximumSwatches) swatches")
        }
        self.swatches = swatches
        self.roleSchemas = roleSchemas
        self.roleModes = roleModes
        self.images = images
        self.catalogs = catalogs
        try validate()
    }

    public func swatch(_ id: String) -> Swatch? { swatchIndex[id].map { swatches[$0] } }

    public func schema(_ id: String) -> RoleSchema? { roleSchemas.first { $0.id == id } }

    public func mode(_ id: String) -> RoleMode? { roleModes.first { $0.id == id } }

    public func image(_ id: String) -> BoundImage? { images.first { $0.id == id } }

    /// The catalogue of exactly this namespace and edition.
    public func catalog(_ namespace: String, edition: String) -> ColorCatalog? {
        catalogs.first { $0.namespace == namespace && $0.edition == edition }
    }

    /// A copy with more catalogues bound.
    public func binding(_ more: [ColorCatalog]) throws(ColorGraphicsError) -> ColorContext {
        try ColorContext(swatches: swatches, roleSchemas: roleSchemas, roleModes: roleModes, images: images, catalogs: catalogs + more)
    }

    /// A copy with more swatches (for example a catalogue's reference swatches).
    public func adding(_ more: [Swatch]) throws(ColorGraphicsError) -> ColorContext {
        try ColorContext(swatches: swatches + more, roleSchemas: roleSchemas, roleModes: roleModes, images: images, catalogs: catalogs)
    }

    private var swatchIndex: [String: Int] {
        Dictionary(swatches.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { a, _ in a })
    }

    private func validate() throws(ColorGraphicsError) {
        var seen = Set<String>()
        for (i, s) in swatches.enumerated() {
            guard seen.insert(s.id).inserted else {
                throw ColorGraphicsError(.duplicateID, at: "/swatches/\(i)/id", "swatch ID \"\(s.id)\" is used twice")
            }
        }
        var schemaIDs = Set<String>()
        for (i, schema) in roleSchemas.enumerated() {
            guard schemaIDs.insert(schema.id).inserted else {
                throw ColorGraphicsError(.duplicateID, at: "/roleSchemas/\(i)/id", "role schema \"\(schema.id)\" is declared twice")
            }
            var roles = Set<String>()
            for (j, role) in schema.roles.enumerated() {
                guard roles.insert(role.id).inserted else {
                    throw ColorGraphicsError(.duplicateID, at: "/roleSchemas/\(i)/roles/\(j)/id", "role \"\(role.id)\" is declared twice")
                }
            }
            for (j, pair) in schema.pairs.enumerated() {
                for (side, role) in [("foreground", pair.foreground), ("background", pair.background)] where !roles.contains(role) {
                    throw ColorGraphicsError(.unknownRole, at: "/roleSchemas/\(i)/pairs/\(j)/\(side)", "pair names undeclared role \"\(role)\"")
                }
            }
        }
        var imageIDs = Set<String>()
        for (i, image) in images.enumerated() where !imageIDs.insert(image.id).inserted {
            throw ColorGraphicsError(.duplicateID, at: "/images/\(i)/id", "image \"\(image.id)\" is bound twice")
        }
        var catalogKeys = Set<String>()
        for (i, c) in catalogs.enumerated() where !catalogKeys.insert("\(c.namespace)@\(c.edition)").inserted {
            throw ColorGraphicsError(.duplicateID, at: "/catalogs/\(i)", "catalogue \(c.namespace) \(c.edition) is bound twice")
        }
        var modeIDs = Set<String>()
        for (i, mode) in roleModes.enumerated() {
            guard modeIDs.insert(mode.id).inserted else {
                throw ColorGraphicsError(.duplicateID, at: "/roleModes/\(i)/id", "mode \"\(mode.id)\" is declared twice")
            }
            guard let schema = schema(mode.schemaID) else {
                throw ColorGraphicsError(.unknownSchema, at: "/roleModes/\(i)/schemaID", "unknown role schema \"\(mode.schemaID)\"")
            }
            guard schema.version == mode.schemaVersion else {
                throw ColorGraphicsError(.schemaMismatch, at: "/roleModes/\(i)/schemaVersion",
                                         "mode binds \(schema.id) version \(mode.schemaVersion), the context has version \(schema.version)")
            }
            for role in mode.bindings.keys.sorted() {
                let path = "/roleModes/\(i)/bindings/\(role)"
                guard schema.role(role) != nil else {
                    throw ColorGraphicsError(.unknownRole, at: path, "role \"\(role)\" is not in schema \(schema.id)")
                }
                switch mode.bindings[role]! {
                case .swatch(let id) where swatch(id) == nil:
                    throw ColorGraphicsError(.unknownSwatch, at: path, "unknown swatch \"\(id)\"")
                case .alias(let target) where schema.role(target) == nil:
                    throw ColorGraphicsError(.unknownRole, at: path, "alias names undeclared role \"\(target)\"")
                default: break
                }
            }
        }
    }
}
