// SPDX-License-Identifier: Apache-2.0

/// The admitted profiles. Profiles of later waves are known by name and
/// reported as ``ColorDiagnostic/Code/plannedProfile``.
public enum ColorProfile: String, Hashable, Sendable, CaseIterable, Codable {
    case swatch = "color-swatch"
    case palette = "color-palette"
    case table = "color-table"
    case roleBoard = "color-role-board"
    case themeMatrix = "color-theme-matrix"
    case proportionStrip = "color-proportion-strip"
    case gradientBar = "color-gradient-bar"
    case gradientSamples = "color-gradient-samples"
    case grid = "direct-color-grid"
    case toneScale = "color-tone-scale"
    case hueWheel = "color-hue-wheel"
    case hueSpectrum = "color-hue-spectrum"
    case imagePalette = "image-palette"
    case contrastMatrix = "color-contrast-matrix"
    case visionPreview = "color-vision-preview"

    /// The input kind the profile reads.
    public var inputKind: String {
        switch self {
        case .swatch: "swatch"
        case .palette: "palette"
        case .table: "colorTable"
        case .roleBoard: "roleBoard"
        case .themeMatrix: "themeMatrix"
        case .proportionStrip: "colorProportion"
        case .gradientBar, .gradientSamples: "gradient"
        case .grid: "grid"
        case .toneScale: "toneScale"
        case .hueWheel: "hueWheel"
        case .hueSpectrum: "hueSpectrum"
        case .imagePalette: "imagePalette"
        case .contrastMatrix: "contrastMatrix"
        case .visionPreview: "visionPreview"
        }
    }

    /// The wave that admitted the profile.
    public var wave: String {
        switch self {
        case .swatch, .palette, .table, .roleBoard, .themeMatrix: "CG02"
        case .proportionStrip: "CG02B"
        case .gradientBar, .gradientSamples, .grid, .toneScale, .hueWheel, .hueSpectrum: "CG03"
        case .imagePalette: "CG03B"
        case .contrastMatrix: "CG03C"
        case .visionPreview: "CG05"
        }
    }

    /// Catalogued profiles that are not implemented yet, with their wave.
    public static let planned: [String: String] = [:]
}

/// The drawing area.
public struct ColorFrame: Hashable, Sendable {
    public enum Unit: String, Hashable, Sendable { case pt, px }

    public var width: Double
    public var height: Double
    public var unit: Unit
    public var padding: Double

    public init(width: Double, height: Double, unit: Unit = .pt, padding: Double = 24) throws(ColorGraphicsError) {
        let limit = ColorGraphicsLimits.maximumFrameSide
        guard width.isFinite, height.isFinite, width > 0, height > 0, width <= limit, height <= limit else {
            throw ColorGraphicsError(.invalidFrame, at: "/frame", "width and height must be finite, positive and at most \(Int(limit))")
        }
        guard padding.isFinite, padding >= 0, 2 * padding < width, 2 * padding < height else {
            throw ColorGraphicsError(.invalidFrame, at: "/frame/padding", "padding must be non-negative and leave a positive content area")
        }
        self.width = width
        self.height = height
        self.unit = unit
        self.padding = padding
    }

    public var contentWidth: Double { width - 2 * padding }
    public var contentHeight: Double { height - 2 * padding }
}

/// Text a swatch can be labelled with. Absent data is stated, never guessed.
public enum LabelField: String, Hashable, Sendable, CaseIterable {
    case id, name, hex, rgb, catalog, entryID, resolution, role
    /// Gradient parameter of a sample.
    case position
    /// Tone-scale key.
    case index
    /// Share of a proportion entry, in percent of the denominator.
    case share
    /// Weight of a proportion entry, in the units of the denominator.
    case count
    /// Hue angle in the declared model.
    case hue
    /// Pixel count of an extracted colour, with its share.
    case population
    /// Rank of an extracted colour.
    case rank
    /// Contrast pair fields.
    case foreground, background, ratio, criterion
    /// Vision preview fields.
    case mode, severity
}

/// A named subset of a palette.
public struct PaletteGroup: Hashable, Sendable {
    public var id: String
    public var label: String
    public var swatches: [String]

    public init(id: String, label: String, swatches: [String]) {
        self.id = id
        self.label = label
        self.swatches = swatches
    }
}

/// The tagged input of a request.
public enum ColorInput: Hashable, Sendable {
    case swatch(String)
    case palette(swatches: [String], groups: [PaletteGroup])
    case colorTable(swatches: [String])
    case roleBoard(schemaID: String, modeID: String)
    case themeMatrix(schemaID: String, modeIDs: [String])
    case colorProportion(ProportionInput)
    case gradient(GradientInput)
    case grid(GridInput)
    case toneScale(ToneScaleInput)
    case hueWheel(HueWheelInput)
    case hueSpectrum(HueSpectrumInput)
    case imagePalette(ImagePaletteInput)
    case contrastMatrix(ContrastMatrixInput)
    case visionPreview(VisionPreviewInput)

    public var kind: String {
        switch self {
        case .swatch: "swatch"
        case .palette: "palette"
        case .colorTable: "colorTable"
        case .roleBoard: "roleBoard"
        case .themeMatrix: "themeMatrix"
        case .colorProportion: "colorProportion"
        case .gradient: "gradient"
        case .grid: "grid"
        case .toneScale: "toneScale"
        case .hueWheel: "hueWheel"
        case .hueSpectrum: "hueSpectrum"
        case .imagePalette: "imagePalette"
        case .contrastMatrix: "contrastMatrix"
        case .visionPreview: "visionPreview"
        }
    }
}

public enum ChipShape: String, Hashable, Sendable, CaseIterable {
    /// The chip fills the space the labels leave.
    case rectangle
    /// A square chip with the labels beside it.
    case square
}

public enum PaletteLayout: String, Hashable, Sendable, CaseIterable {
    case strip, grid, groups
}

public enum TableColumn: String, Hashable, Sendable, CaseIterable {
    case id, name, swatch, hex, rgb, catalog, entryID, resolution
}

/// What happens to a required role without a binding.
public enum MissingPolicy: String, Hashable, Sendable, CaseIterable {
    /// Resolution fails.
    case strict
    /// The role is drawn as an explicit, labelled gap.
    case annotate
}

/// Profile-specific parameters, with defaults made explicit.
public enum ColorParameters: Hashable, Sendable {
    case swatch(labels: [LabelField], chipShape: ChipShape)
    case palette(layout: PaletteLayout, labels: [LabelField])
    case table(columns: [TableColumn], pageSize: Int?)
    case roleBoard(missingPolicy: MissingPolicy, groupOrder: [String]?, showPairs: Bool, labels: [LabelField])
    case themeMatrix(missingPolicy: MissingPolicy, labels: [LabelField])
    case proportionStrip(orientation: Orientation, labels: [LabelField], showResidual: Bool)
    case gradientBar(orientation: Orientation, showStops: Bool, ticks: [Double])
    case gradientSamples(count: Int, rule: SampleRule, labels: [LabelField], orientation: Orientation)
    case grid(labels: [LabelField])
    case toneScale(orientation: Orientation, labels: [LabelField])
    case hueWheel(radial: RadialPolicy, neutral: NeutralPolicy, hueGuide: Bool, labels: [LabelField])
    case hueSpectrum(layout: SpectrumLayout, labels: [LabelField], showGuide: Bool)
    case imagePalette(layout: ImagePaletteLayout, aspect: AspectPolicy, labels: [LabelField], showPopulation: Bool)
    case contrastMatrix(layout: ContrastLayout, labels: [LabelField], showCriterion: Bool)
    case visionPreview(layout: VisionLayout, labels: [LabelField], showMode: Bool)
}

/// One request to draw one colour graphic.
public struct ColorRequest: Hashable, Sendable {
    public static let schemaVersion = 1

    public var profile: ColorProfile
    public var input: ColorInput
    public var frame: ColorFrame
    public var parameters: ColorParameters

    /// Checks that input and parameters belong to `profile`.
    public init(profile: ColorProfile, input: ColorInput, frame: ColorFrame, parameters: ColorParameters) throws(ColorGraphicsError) {
        guard input.kind == profile.inputKind else {
            throw ColorGraphicsError(.inputKindMismatch, at: "/input/kind",
                                     "profile \(profile.rawValue) reads \(profile.inputKind), not \(input.kind)")
        }
        let matches = switch (profile, parameters) {
        case (.swatch, .swatch), (.palette, .palette), (.table, .table), (.roleBoard, .roleBoard), (.themeMatrix, .themeMatrix),
             (.proportionStrip, .proportionStrip), (.gradientBar, .gradientBar), (.gradientSamples, .gradientSamples),
             (.grid, .grid), (.toneScale, .toneScale), (.hueWheel, .hueWheel), (.hueSpectrum, .hueSpectrum),
             (.imagePalette, .imagePalette), (.contrastMatrix, .contrastMatrix), (.visionPreview, .visionPreview): true
        default: false
        }
        guard matches else { throw ColorGraphicsError(.invalidValue, at: "/parameters", "parameters do not belong to \(profile.rawValue)") }
        self.profile = profile
        self.input = input
        self.frame = frame
        self.parameters = parameters
    }
}
