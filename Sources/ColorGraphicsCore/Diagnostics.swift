// SPDX-License-Identifier: Apache-2.0

/// One finding about a request, its bound context or its layout.
///
/// Every check of the engine reports through a diagnostic with a stable
/// ``Code`` and a JSON-pointer-like ``path``. Errors stop resolution and are
/// thrown as ``ColorGraphicsError``; warnings and notes travel with the
/// resolved spec and scene.
public struct ColorDiagnostic: Hashable, Sendable, Codable, CustomStringConvertible {
    public enum Severity: String, Hashable, Sendable, Codable {
        case error, warning, note
    }

    public enum Code: String, Hashable, Sendable, Codable, CaseIterable {
        case invalidJSON = "invalid-json"
        case unknownField = "unknown-field"
        case missingField = "missing-field"
        case invalidValue = "invalid-value"
        case unsupportedSchemaVersion = "unsupported-schema-version"
        case unknownProfile = "unknown-profile"
        case plannedProfile = "planned-profile"
        case inputKindMismatch = "input-kind-mismatch"
        case invalidFrame = "invalid-frame"
        case unsupportedColorSpace = "unsupported-color-space"
        case invalidComponent = "invalid-component"
        case sourceMismatch = "source-mismatch"
        case duplicateID = "duplicate-id"
        case unknownSwatch = "unknown-swatch"
        case unavailablePreview = "unavailable-preview"
        case unknownSchema = "unknown-schema"
        case unknownMode = "unknown-mode"
        case schemaMismatch = "schema-mismatch"
        case unknownRole = "unknown-role"
        case missingRequiredRole = "missing-required-role"
        case missingOptionalRole = "missing-optional-role"
        case aliasCycle = "alias-cycle"
        case aliasTargetMissing = "alias-target-missing"
        case aliasDepthExceeded = "alias-depth-exceeded"
        case invalidGroups = "invalid-groups"
        case limitExceeded = "limit-exceeded"
        case outOfGamut = "out-of-gamut"
        case labelTruncated = "label-truncated"
        case layoutOverflow = "layout-overflow"
        case achromaticHue = "achromatic-hue"
        case missingCell = "missing-cell"
        case unverifiedPopulation = "unverified-population"
        case gradientApproximation = "gradient-approximation"
        case unknownImage = "unknown-image"
        case emptyPopulation = "empty-population"
        case populationMismatch = "population-mismatch"
        case clusterPopulation = "cluster-population"
        case noContrastRatio = "no-contrast-ratio"
        case unknownCatalogEntry = "unknown-catalog-entry"
        case catalogEditionMismatch = "catalog-edition-mismatch"
        case missingProvenance = "missing-provenance"
        case rightsNotAdmitted = "rights-not-admitted"
        case unsupportedToken = "unsupported-token"
    }

    public var severity: Severity
    public var code: Code
    /// Where the finding is, such as `/input/swatches/2` or `/roleModes/brand-light/bindings/accent`.
    public var path: String
    public var message: String

    public init(_ severity: Severity, _ code: Code, at path: String, _ message: String) {
        self.severity = severity
        self.code = code
        self.path = path
        self.message = message
    }

    public var description: String { "\(severity.rawValue) \(code.rawValue) at \(path.isEmpty ? "/" : path): \(message)" }
}

/// Resolution failed. Holds at least one error diagnostic.
public struct ColorGraphicsError: Error, Hashable, Sendable, CustomStringConvertible {
    public let diagnostics: [ColorDiagnostic]

    public init(_ diagnostics: [ColorDiagnostic]) {
        precondition(!diagnostics.isEmpty, "an error carries at least one diagnostic")
        self.diagnostics = diagnostics
    }

    public init(_ code: ColorDiagnostic.Code, at path: String, _ message: String) {
        self.init([ColorDiagnostic(.error, code, at: path, message)])
    }

    /// The code of the first error.
    public var code: ColorDiagnostic.Code { diagnostics[0].code }

    public var description: String { diagnostics.map(\.description).joined(separator: "\n") }
}

/// Fixed bounds that keep inputs and output small and predictable.
public enum ColorGraphicsLimits {
    /// The most swatches in one context.
    public static let maximumSwatches = 4096
    /// The most entries in one palette, table or role schema.
    public static let maximumEntries = 512
    /// The most modes in a theme matrix.
    public static let maximumModes = 16
    /// The longest alias chain from a role to a swatch.
    public static let maximumAliasDepth = 16
    /// The largest frame side, in frame units.
    public static let maximumFrameSide = 10_000.0
    /// The longest identifier or label, in Unicode scalars.
    public static let maximumTextLength = 256
}
