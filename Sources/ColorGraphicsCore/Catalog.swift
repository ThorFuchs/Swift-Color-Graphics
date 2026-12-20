// SPDX-License-Identifier: Apache-2.0
import ColorKit
import Foundation

// CG04: bound colour catalogues (Design/Color-Catalogues.md §1).

/// One pinned upstream source of a catalogue.
public struct CatalogSource: Hashable, Sendable {
    public var name: String
    /// The exact upstream version; never "latest".
    public var version: String
    /// Such as an npm `sha512-…` integrity or a `sha256:` digest.
    public var integrity: String
    /// What was taken from it, such as `names` or `sRGB values`.
    public var use: String?

    public init(name: String, version: String, integrity: String, use: String? = nil) {
        self.name = name
        self.version = version
        self.integrity = integrity
        self.use = use
    }
}

/// The rights a catalogue is used under.
public struct CatalogRights: Hashable, Sendable {
    public enum Disposition: String, Hashable, Sendable, CaseIterable {
        /// Values may be bound and drawn.
        case admitted
        /// Identities only: the catalogue may carry no colour values.
        case referenceOnly
    }

    public var disposition: Disposition
    public var license: String
    public var note: String?

    public init(disposition: Disposition, license: String, note: String? = nil) {
        self.disposition = disposition
        self.license = license
        self.note = note
    }
}

/// One entry of a catalogue.
public struct CatalogEntry: Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String?
    /// nil in a reference-only catalogue.
    public var color: Color?
    /// The value as the source wrote it, such as `#F0F8FF`.
    public var sourceText: String?

    public init(id: String, name: String? = nil, color: Color?, sourceText: String? = nil) {
        self.id = id
        self.name = name
        self.color = color
        self.sourceText = sourceText
    }
}

/// A finite, versioned, caller-bound colour catalogue: offline and read-only.
///
/// A reference `namespace`/`edition`/`entryID` resolves only against a
/// catalogue with exactly that namespace and edition. Another edition of
/// the same namespace is never substituted.
public struct ColorCatalog: Hashable, Sendable {
    public enum EntryKind: String, Hashable, Sendable, CaseIterable {
        /// The value is the entry's definition (CSS named colours): drawn as a colour.
        case definition
        /// The value is a digital preview of a physical or external colour: drawn as a preview.
        case preview
    }

    public var namespace: String
    public var edition: String
    public var title: String?
    public var authority: String?
    public var entryKind: EntryKind
    public var importer: String?
    public var sources: [CatalogSource]
    public var rights: CatalogRights
    /// Entries in catalogue order.
    public private(set) var entries: [CatalogEntry]
    private var index: [String: Int]

    public init(namespace: String, edition: String, title: String? = nil, authority: String? = nil, entryKind: EntryKind,
                importer: String? = nil, sources: [CatalogSource], rights: CatalogRights, entries: [CatalogEntry]) throws(ColorGraphicsError) {
        let path = "/catalogs/\(namespace)@\(edition)"
        guard !sources.isEmpty else {
            throw ColorGraphicsError(.missingProvenance, at: "\(path)/lock", "a catalogue names at least one pinned source")
        }
        for (i, s) in sources.enumerated() where s.version.isEmpty || s.version == "latest" || s.integrity.isEmpty {
            throw ColorGraphicsError(.missingProvenance, at: "\(path)/lock/sources/\(i)", "\(s.name) needs an exact version and an integrity")
        }
        guard entries.count <= ColorGraphicsLimits.maximumSwatches else {
            throw ColorGraphicsError(.limitExceeded, at: "\(path)/entries", "more than \(ColorGraphicsLimits.maximumSwatches) entries")
        }
        var index: [String: Int] = [:]
        for (i, e) in entries.enumerated() {
            guard index[e.id] == nil else {
                throw ColorGraphicsError(.duplicateID, at: "\(path)/entries/\(i)/entryID", "entry \"\(e.id)\" is listed twice")
            }
            if rights.disposition == .referenceOnly, e.color != nil {
                throw ColorGraphicsError(.rightsNotAdmitted, at: "\(path)/entries/\(i)",
                                         "a reference-only catalogue carries no colour values")
            }
            index[e.id] = i
        }
        self.namespace = namespace
        self.edition = edition
        self.title = title
        self.authority = authority
        self.entryKind = entryKind
        self.importer = importer
        self.sources = sources
        self.rights = rights
        self.entries = entries
        self.index = index
    }

    public func entry(_ id: String) -> CatalogEntry? { index[id].map { entries[$0] } }

    /// Reference swatches for the given entries (all when nil), IDs
    /// `prefix + entryID`, in the order asked for. They resolve when this
    /// catalogue is bound in the same context.
    public func referenceSwatches(_ ids: [String]? = nil, idPrefix: String = "") throws(ColorGraphicsError) -> [Swatch] {
        var out: [Swatch] = []
        for id in ids ?? entries.map(\.id) {
            guard let e = entry(id) else {
                throw ColorGraphicsError(.unknownCatalogEntry, at: "/catalogs/\(namespace)@\(edition)", "no entry \"\(id)\"")
            }
            out.append(Swatch(id: idPrefix + e.id, name: e.name ?? e.id,
                              value: .reference(CatalogRef(namespace: namespace, edition: edition, entryID: e.id), preview: nil)))
        }
        return out
    }

    /// The CSS Color 4 named colours (148 entries; `transparent`,
    /// `currentcolor` and system colours excluded), imported by
    /// `tools/import_css_named_colors.py` and locked in
    /// `Catalogs/css-named-color/manifest.json`.
    public static func cssNamedColors() throws(ColorGraphicsError) -> ColorCatalog {
        guard let url = Bundle.module.url(forResource: "css-named-color", withExtension: "json") else {
            throw ColorGraphicsError(.missingField, at: "/catalogs/css-named-color", "the bundled catalogue is missing")
        }
        let data: Data
        do { data = try Data(contentsOf: url) } catch {
            throw ColorGraphicsError(.missingField, at: "/catalogs/css-named-color", "the bundled catalogue cannot be read")
        }
        return try decode(JSONValue.parse(data))
    }

    /// Decodes the catalogue wire form (see `Catalogs/README.md`).
    public static func decode(_ json: JSONValue, at path: String = "") throws(ColorGraphicsError) -> ColorCatalog {
        try decode(JSONReader(json, at: path))
    }

    static func decode(_ r: JSONReader) throws(ColorGraphicsError) -> ColorCatalog {
        let o = try r.object(allowed: ["namespace", "edition", "title", "authority", "entryKind", "lock", "rights", "exclusions", "entries"])
        let lr = try o.required("lock")
        let lo = try lr.object(allowed: ["importer", "sources"])
        var sources: [CatalogSource] = []
        for s in try lo.required("sources").array(maximum: 16) {
            let so = try s.object(allowed: ["name", "version", "integrity", "use"])
            sources.append(CatalogSource(name: try so.required("name").identifier(), version: try so.required("version").identifier(),
                                         integrity: try so.required("integrity").identifier(), use: try so.optional("use")?.string()))
        }
        let ro = try o.required("rights").object(allowed: ["disposition", "license", "note"])
        let rights = CatalogRights(disposition: try ro.required("disposition").enumeration(CatalogRights.Disposition.self),
                                   license: try ro.required("license").string(), note: try ro.optional("note")?.string())
        for x in try o.optional("exclusions")?.array() ?? [] {
            let xo = try x.object(allowed: ["entryID", "reason"])
            _ = try xo.required("entryID").identifier()
            _ = try xo.required("reason").string()
        }
        var entries: [CatalogEntry] = []
        for e in try o.required("entries").array(maximum: ColorGraphicsLimits.maximumSwatches) {
            let eo = try e.object(allowed: ["entryID", "name", "hex", "color"])
            var color: Color?
            var text: String?
            switch (eo.optional("hex"), eo.optional("color")) {
            case (let h?, nil):
                text = try h.string()
                color = try SRGBCodec.color(hex: text!, at: h.path)
            case (nil, let c?):
                color = try ColorContext.decodeColor(c)
            case (nil, nil):
                color = nil
            default:
                throw e.fail(.invalidValue, "an entry has at most one of \"hex\" and \"color\"")
            }
            entries.append(CatalogEntry(id: try eo.required("entryID").identifier(), name: try eo.optional("name")?.string(),
                                        color: color, sourceText: text))
        }
        return try ColorCatalog(namespace: try o.required("namespace").identifier(), edition: try o.required("edition").identifier(),
                                title: try o.optional("title")?.string(), authority: try o.optional("authority")?.string(),
                                entryKind: try o.required("entryKind").enumeration(EntryKind.self),
                                importer: try lo.optional("importer")?.string(), sources: sources, rights: rights, entries: entries)
    }
}
