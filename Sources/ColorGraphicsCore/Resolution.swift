// SPDX-License-Identifier: Apache-2.0

/// How a swatch can be shown.
public enum SwatchAppearance: Hashable, Sendable {
    /// A literal colour, encoded for sRGB output.
    case color(SRGBValue)
    /// A separately supplied preview of a catalogue reference. The preview
    /// is not the referenced colour itself.
    case preview(SRGBValue)
    /// No colour can be shown. Never drawn as white, grey or transparent.
    case unavailable

    public var value: SRGBValue? {
        switch self {
        case .color(let v), .preview(let v): v
        case .unavailable: nil
        }
    }
}

/// A swatch ready to draw, with its source kept.
public struct ResolvedSwatch: Hashable, Sendable {
    public let swatch: Swatch
    public let appearance: SwatchAppearance

    public init(swatch: Swatch, appearance: SwatchAppearance) {
        self.swatch = swatch
        self.appearance = appearance
    }

    /// The text for a label field. Absent data is stated, never guessed.
    public func text(_ field: LabelField) -> String {
        switch field {
        case .id: return swatch.id
        case .name: return swatch.name ?? "(no name)"
        case .hex:
            switch appearance {
            case .color(let v):
                if case .reference = swatch.value { return v.hex }
                // Prefer the author's literal; validation proved it equal.
                if let s = swatch.source, s.encoding == "hex-srgb", let text = s.text { return text.uppercased() }
                return v.hex
            case .preview(let v): return "\(v.hex) (preview)"
            case .unavailable: return "no preview"
            }
        case .rgb: return appearance.value?.rgbText ?? "no preview"
        case .catalog:
            guard case .reference(let ref, _) = swatch.value else { return "not catalogued" }
            return "\(ref.namespace) ed. \(ref.edition)"
        case .entryID:
            guard case .reference(let ref, _) = swatch.value else { return "—" }
            return ref.entryID
        case .resolution:
            switch appearance {
            case .color:
                if case .reference = swatch.value { return "catalogue definition" }
                return "literal"
            case .preview: return "preview only"
            case .unavailable: return "unavailable"
            }
        case .role, .position, .index, .share, .count, .hue, .population, .rank, .foreground, .background, .ratio, .criterion, .mode, .severity:
            // Contextual fields: the projection supplies them.
            return ""
        }
    }
}

/// A role of one mode after alias resolution.
public struct ResolvedRole: Hashable, Sendable {
    public enum State: Hashable, Sendable {
        /// Bound to a swatch, directly or through aliases (`aliasPath` lists
        /// the roles passed, empty for a direct binding).
        case assigned(ResolvedSwatch, aliasPath: [String])
        /// Not bound. Only reached for optional roles, or required roles
        /// under ``MissingPolicy/annotate``.
        case missing
    }

    public let definition: RoleDefinition
    public let state: State

    public var swatch: ResolvedSwatch? {
        if case .assigned(let s, _) = state { return s }
        return nil
    }
}

/// All roles of one mode, in schema order.
public struct ResolvedMode: Hashable, Sendable {
    public let mode: RoleMode
    public let roles: [ResolvedRole]

    public func role(_ id: String) -> ResolvedRole? { roles.first { $0.definition.id == id } }
}

/// A labelled group of palette entries.
public struct ResolvedGroup: Hashable, Sendable {
    public let label: String
    public let entries: [ResolvedSwatch]
}

/// The roles of one schema group.
public struct ResolvedRoleGroup: Hashable, Sendable {
    public let label: String
    public let roles: [ResolvedRole]
}

/// A foreground/background pair of a mode. Shown, not certified: a pair
/// preview is no contrast or accessibility claim.
public struct ResolvedPair: Hashable, Sendable {
    public let pair: RolePair
    public let foreground: ResolvedRole
    public let background: ResolvedRole
}

/// The complete, validated form of a request with every default made explicit.
public struct ColorSpec: Hashable, Sendable {
    public enum Content: Hashable, Sendable {
        case swatch(ResolvedSwatch, labels: [LabelField], chipShape: ChipShape)
        case palette(entries: [ResolvedSwatch], groups: [ResolvedGroup], layout: PaletteLayout, labels: [LabelField])
        case table(rows: [ResolvedSwatch], columns: [TableColumn], pageSize: Int?)
        case roleBoard(schema: RoleSchema, mode: ResolvedMode, groups: [ResolvedRoleGroup], pairs: [ResolvedPair], labels: [LabelField])
        case themeMatrix(schema: RoleSchema, modes: [ResolvedMode], labels: [LabelField])
        case proportionStrip(basis: ProportionBasis, denominator: Double, shares: [ResolvedShare], residual: Double,
                             orientation: Orientation, labels: [LabelField])
        case gradientBar(ResolvedGradient, orientation: Orientation, showStops: Bool, ticks: [Double])
        case gradientSamples(ResolvedGradient, samples: [GradientSample], labels: [LabelField], orientation: Orientation)
        case grid(cells: [[ResolvedSwatch?]], rowKeys: [String], columnKeys: [String], labels: [LabelField])
        case toneScale(family: String, indexMeaning: String, steps: [ResolvedToneStep], orientation: Orientation, labels: [LabelField])
        case hueWheel(entries: [HueEntry], relations: [HueRelation], radial: RadialPolicy, neutral: NeutralPolicy,
                      hueGuide: Bool, labels: [LabelField])
        case hueSpectrum(HueSpectrumInput, samples: [HueSample], layout: SpectrumLayout, labels: [LabelField], showGuide: Bool)
        case imagePalette(image: BoundImage, result: PaletteExtractionResult, layout: ImagePaletteLayout, aspect: AspectPolicy,
                          labels: [LabelField], showPopulation: Bool)
        /// Rows are foregrounds, columns backgrounds.
        case contrastMatrix(pairs: [[ContrastPair]], criterion: ContrastCriterion?, layout: ContrastLayout, labels: [LabelField], showCriterion: Bool)
        /// Outer index = mode, inner = swatch, in input order.
        case visionPreview(cells: [[VisionCell]], layout: VisionLayout, labels: [LabelField], showMode: Bool)
    }

    public let profile: ColorProfile
    public let frame: ColorFrame
    public let content: Content
    /// Warnings and notes found while resolving.
    public let diagnostics: [ColorDiagnostic]
}

/// Resolves requests against a bound context.
public enum ColorResolver {
    public static func resolve(_ request: ColorRequest, in context: ColorContext) throws(ColorGraphicsError) -> ColorSpec {
        var notes: [ColorDiagnostic] = []
        let content: ColorSpec.Content
        switch (request.input, request.parameters) {
        case (.swatch(let id), .swatch(let labels, let shape)):
            let s = try swatch(id, in: context, at: "/input/swatch", notes: &notes)
            content = .swatch(s, labels: labels, chipShape: shape)

        case (.palette(let ids, let groups), .palette(let layout, let labels)):
            let entries = try swatches(ids, in: context, at: "/input/swatches", notes: &notes)
            var resolvedGroups: [ResolvedGroup] = []
            if !groups.isEmpty || layout == .groups {
                resolvedGroups = try paletteGroups(groups, ids: ids, entries: entries)
            }
            content = .palette(entries: entries, groups: resolvedGroups, layout: layout, labels: labels)

        case (.colorTable(let ids), .table(let columns, let pageSize)):
            content = .table(rows: try swatches(ids, in: context, at: "/input/swatches", notes: &notes), columns: columns, pageSize: pageSize)

        case (.roleBoard(let schemaID, let modeID), .roleBoard(let policy, let groupOrder, let showPairs, let labels)):
            let schema = try schema(schemaID, in: context)
            let mode = try resolveMode(modeID, schema: schema, policy: policy, in: context, at: "/input/modeID", notes: &notes)
            let groups = try roleGroups(schema: schema, mode: mode, order: groupOrder)
            let pairs = showPairs ? schema.pairs.map { ResolvedPair(pair: $0, foreground: mode.role($0.foreground)!, background: mode.role($0.background)!) } : []
            content = .roleBoard(schema: schema, mode: mode, groups: groups, pairs: pairs, labels: labels)

        case (.themeMatrix(let schemaID, let modeIDs), .themeMatrix(let policy, let labels)):
            let schema = try schema(schemaID, in: context)
            var seen = Set<String>()
            var modes: [ResolvedMode] = []
            for (i, id) in modeIDs.enumerated() {
                guard seen.insert(id).inserted else {
                    throw ColorGraphicsError(.duplicateID, at: "/input/modeIDs/\(i)", "mode \"\(id)\" is listed twice")
                }
                modes.append(try resolveMode(id, schema: schema, policy: policy, in: context, at: "/input/modeIDs/\(i)", notes: &notes))
            }
            content = .themeMatrix(schema: schema, modes: modes, labels: labels)

        default:
            content = try resolvePath(request, in: context, notes: &notes)
        }
        return ColorSpec(profile: request.profile, frame: request.frame, content: content, diagnostics: notes)
    }

    static func swatch(_ id: String, in context: ColorContext, at path: String, notes: inout [ColorDiagnostic]) throws(ColorGraphicsError) -> ResolvedSwatch {
        guard let s = context.swatch(id) else { throw ColorGraphicsError(.unknownSwatch, at: path, "unknown swatch \"\(id)\"") }
        let appearance: SwatchAppearance
        switch s.value {
        case .color(let c): appearance = .color(try SRGBCodec.encode(c, at: path))
        case .reference(_, let preview?): appearance = .preview(try SRGBCodec.encode(preview, at: path))
        case .reference(let ref, nil):
            appearance = try catalogAppearance(ref, in: context, at: path, notes: &notes)
        }
        return ResolvedSwatch(swatch: s, appearance: appearance)
    }

    /// A reference without its own preview, resolved against a bound catalogue
    /// of exactly its namespace and edition.
    static func catalogAppearance(_ ref: CatalogRef, in context: ColorContext, at path: String,
                                  notes: inout [ColorDiagnostic]) throws(ColorGraphicsError) -> SwatchAppearance {
        guard let catalog = context.catalog(ref.namespace, edition: ref.edition) else {
            let others = context.catalogs.filter { $0.namespace == ref.namespace }.map(\.edition)
            if others.isEmpty {
                notes.append(ColorDiagnostic(.note, .unavailablePreview, at: path,
                                             "\(ref.namespace)/\(ref.entryID) has no approved preview; drawn as unavailable"))
            } else {
                notes.append(ColorDiagnostic(.warning, .catalogEditionMismatch, at: path,
                                             "\(ref.namespace) is bound as \(others.joined(separator: ", ")), the reference names \(ref.edition); no other edition is substituted"))
            }
            return .unavailable
        }
        guard let entry = catalog.entry(ref.entryID) else {
            throw ColorGraphicsError(.unknownCatalogEntry, at: path, "\(ref.namespace) \(ref.edition) has no entry \"\(ref.entryID)\"")
        }
        if let conditions = ref.conditions {
            notes.append(ColorDiagnostic(.note, .unavailablePreview, at: path,
                                         "\(ref.namespace) \(ref.edition) records no conditions; \(ref.entryID) under \"\(conditions)\" is drawn as unavailable"))
            return .unavailable
        }
        guard let color = entry.color else {
            notes.append(ColorDiagnostic(.note, .unavailablePreview, at: path,
                                         "\(ref.namespace) \(ref.edition) is reference-only; \(ref.entryID) has no value"))
            return .unavailable
        }
        let value = try SRGBCodec.encode(color, at: path)
        return catalog.entryKind == .definition ? .color(value) : .preview(value)
    }

    static func swatches(_ ids: [String], in context: ColorContext, at path: String, notes: inout [ColorDiagnostic]) throws(ColorGraphicsError) -> [ResolvedSwatch] {
        var result: [ResolvedSwatch] = []
        for (i, id) in ids.enumerated() { result.append(try swatch(id, in: context, at: "\(path)/\(i)", notes: &notes)) }
        return result
    }

    /// Groups must partition the palette: every listed swatch in exactly one group.
    static func paletteGroups(_ groups: [PaletteGroup], ids: [String], entries: [ResolvedSwatch]) throws(ColorGraphicsError) -> [ResolvedGroup] {
        guard !groups.isEmpty else {
            throw ColorGraphicsError(.invalidGroups, at: "/parameters/layout", "the groups layout needs input groups")
        }
        guard Set(ids).count == ids.count else {
            throw ColorGraphicsError(.invalidGroups, at: "/input/swatches", "a grouped palette lists each swatch once")
        }
        var assigned: [String: String] = [:]
        var groupIDs = Set<String>()
        var result: [ResolvedGroup] = []
        for (i, g) in groups.enumerated() {
            guard groupIDs.insert(g.id).inserted else {
                throw ColorGraphicsError(.duplicateID, at: "/input/groups/\(i)/id", "group \"\(g.id)\" is declared twice")
            }
            var members: [ResolvedSwatch] = []
            for (j, id) in g.swatches.enumerated() {
                let path = "/input/groups/\(i)/swatches/\(j)"
                guard let index = ids.firstIndex(of: id) else {
                    throw ColorGraphicsError(.invalidGroups, at: path, "\"\(id)\" is not in the palette")
                }
                if let other = assigned[id] {
                    throw ColorGraphicsError(.invalidGroups, at: path, "\"\(id)\" is already in group \(other)")
                }
                assigned[id] = g.id
                members.append(entries[index])
            }
            result.append(ResolvedGroup(label: g.label, entries: members))
        }
        if let loose = ids.first(where: { assigned[$0] == nil }) {
            throw ColorGraphicsError(.invalidGroups, at: "/input/groups", "\"\(loose)\" is in no group; groups must cover the palette")
        }
        return result
    }

    static func schema(_ id: String, in context: ColorContext) throws(ColorGraphicsError) -> RoleSchema {
        guard let s = context.schema(id) else { throw ColorGraphicsError(.unknownSchema, at: "/input/schemaID", "unknown role schema \"\(id)\"") }
        return s
    }

    static func resolveMode(_ id: String, schema: RoleSchema, policy: MissingPolicy, in context: ColorContext,
                            at path: String, notes: inout [ColorDiagnostic]) throws(ColorGraphicsError) -> ResolvedMode {
        guard let mode = context.mode(id) else { throw ColorGraphicsError(.unknownMode, at: path, "unknown mode \"\(id)\"") }
        guard mode.schemaID == schema.id, mode.schemaVersion == schema.version else {
            throw ColorGraphicsError(.schemaMismatch, at: path,
                                     "mode \(id) binds \(mode.schemaID) v\(mode.schemaVersion), the request names \(schema.id) v\(schema.version)")
        }
        var roles: [ResolvedRole] = []
        for role in schema.roles {
            let rolePath = "/roleModes/\(id)/bindings/\(role.id)"
            var visited: [String] = [role.id]
            var current = role.id
            var state: ResolvedRole.State?
            while state == nil {
                switch mode.bindings[current] {
                case .swatch(let swatchID)?:
                    state = .assigned(try swatch(swatchID, in: context, at: rolePath, notes: &notes), aliasPath: Array(visited.dropFirst()))
                case .alias(let target)?:
                    if visited.contains(target) {
                        throw ColorGraphicsError(.aliasCycle, at: rolePath, "alias cycle " + (visited + [target]).joined(separator: " → "))
                    }
                    guard visited.count <= ColorGraphicsLimits.maximumAliasDepth else {
                        throw ColorGraphicsError(.aliasDepthExceeded, at: rolePath, "alias chain longer than \(ColorGraphicsLimits.maximumAliasDepth)")
                    }
                    visited.append(target)
                    current = target
                case nil where current != role.id:
                    let message = "alias \(visited.joined(separator: " → ")) ends at unbound role \(current)"
                    guard policy == .annotate || !role.required else {
                        throw ColorGraphicsError(.aliasTargetMissing, at: rolePath, message)
                    }
                    notes.append(ColorDiagnostic(.warning, .aliasTargetMissing, at: rolePath, message))
                    state = .missing
                case nil:
                    if role.required {
                        guard policy == .annotate else {
                            throw ColorGraphicsError(.missingRequiredRole, at: rolePath, "required role \(role.id) has no binding in mode \(id)")
                        }
                        notes.append(ColorDiagnostic(.warning, .missingRequiredRole, at: rolePath, "required role \(role.id) is unassigned; drawn as missing"))
                    } else {
                        notes.append(ColorDiagnostic(.note, .missingOptionalRole, at: rolePath, "optional role \(role.id) is unassigned"))
                    }
                    state = .missing
                }
            }
            roles.append(ResolvedRole(definition: role, state: state!))
        }
        return ResolvedMode(mode: mode, roles: roles)
    }

    static let ungrouped = "Ungrouped"

    static func roleGroups(schema: RoleSchema, mode: ResolvedMode, order: [String]?) throws(ColorGraphicsError) -> [ResolvedRoleGroup] {
        var names: [String] = []
        for role in schema.roles {
            let g = role.group ?? ungrouped
            if !names.contains(g) { names.append(g) }
        }
        if let order {
            guard order.count == names.count, Set(order) == Set(names) else {
                throw ColorGraphicsError(.invalidGroups, at: "/parameters/groupOrder",
                                         "groupOrder must list each schema group once: " + names.joined(separator: ", "))
            }
            names = order
        }
        return names.map { name in ResolvedRoleGroup(label: name, roles: mode.roles.filter { ($0.definition.group ?? ungrouped) == name }) }
    }
}
