// SPDX-License-Identifier: Apache-2.0
import ColorGraphics
import ColorGraphicsCore
import ColorGraphicsSVG
import DiagramKit
import Foundation
#if canImport(CoreGraphics) && canImport(CoreText)
import ColorGraphicsPDF
#endif

extension DiagramLanguage {
    /// Colour graphics: one `*.color.json` document with a context and a request.
    public static let color = DiagramLanguage(id: "color")!
}

/// A colour graphic before it becomes artwork: the scene and its SVG.
public struct ColorDrawing: Sendable {
    /// The laid-out scene, in the request's frame units.
    public let scene: ColorScene
    /// The scene as a standalone SVG document.
    public let svg: String
}

/// The source of a `color` diagram: the bound context and one request.
///
/// ```json
/// {"context": {"swatches": [...], "roleSchemas": [...], "roleModes": [...]},
///  "bind": ["css-named-color"],
///  "request": {"schemaVersion": 1, "profile": "color-palette", ...}}
/// ```
///
/// `bind` names built-in catalogues; the context may also carry its own
/// `catalogs` and `images`.
public struct ColorDiagramSource: Sendable {
    /// The context after binding the catalogues named in `bind`.
    public var context: ColorContext
    /// The one profile request the document draws.
    public var request: ColorRequest

    /// Reads a document strictly: unknown top-level keys, a missing `context`
    /// or `request`, and unknown `bind` names fail with the JSON pointer of
    /// the offending value.
    public init(json: String) throws(ColorGraphicsError) {
        let value = try JSONValue.parse(Data(json.utf8))
        guard case .object(let root) = value else {
            throw ColorGraphicsError(.invalidValue, at: "", "a color diagram is an object with \"context\" and \"request\"")
        }
        for key in root.keys.sorted() where !["context", "request", "bind"].contains(key) {
            throw ColorGraphicsError(.unknownField, at: "/\(key)", "unknown field \"\(key)\"")
        }
        guard let c = root["context"] else { throw ColorGraphicsError(.missingField, at: "/context", "missing field \"context\"") }
        guard let r = root["request"] else { throw ColorGraphicsError(.missingField, at: "/request", "missing field \"request\"") }
        var context = try ColorContext.decode(c)
        if case .array(let names)? = root["bind"] {
            for (i, name) in names.enumerated() {
                guard case .string("css-named-color") = name else {
                    throw ColorGraphicsError(.invalidValue, at: "/bind/\(i)", "built-in catalogues: css-named-color")
                }
                context = try context.binding([ColorCatalog.cssNamedColors()])
            }
        } else if root["bind"] != nil {
            throw ColorGraphicsError(.invalidValue, at: "/bind", "bind is an array of catalogue names")
        }
        self.context = context
        self.request = try ColorRequest.decode(r)
    }
}

/// Swift-Color-Graphics as a Swift-DiagramKit engine, so that
/// Swift-Diagram-Engine draws swatches, palettes, role boards, gradients,
/// hue wheels, image palettes, contrast matrices and colour-vision previews
/// next to the other engines.
///
/// ```swift
/// let registry = try DiagramRegistry(ColorDiagramEngine.registrations)
/// let artwork = try await registry.render(DiagramRequest(language: .color, source: json))
/// ```
///
/// - Language `color`: fence `color`, files `*.color.json`; the source is a
///   ``ColorDiagramSource`` document.
/// - `DiagramRequest/chartSize` replaces the request's frame size (padding kept).
/// - The sheet is light in both appearances, so `supportsDarkAppearance` is false.
///   `DiagramRequest/style` gives the sheet around the swatches the background, ink
///   and line colour of a document (``ColorGraphics/SheetColors``), light or dark.
///   Swatch colours are data and are never restyled, so its accent and palette have
///   no use here. The font stays Helvetica, whose widths fit the texts.
/// - Drawn natively off the main actor: SVG everywhere, PDF with CoreGraphics
///   on Apple platforms (elsewhere ``artwork(for:)`` reports
///   `DiagramError/engine(_:)`; use ``drawing(for:)``).
@MainActor
public final class ColorDiagramEngine: DiagramEngine {
    /// The version recorded in every artwork: `ColorGraphicsEngine.version` and the revision of how a
    /// request, with its document style, becomes a scene.
    public nonisolated static let engineVersion = ColorGraphicsEngine.version + "+request.2"
    /// The package that provides the engine.
    public nonisolated static let packageName = "Swift-Color-Graphics"
    /// The largest source accepted, in UTF-8 bytes (4 MiB).
    public nonisolated static let maximumSourceLength = 4 << 20

    /// Language, fence, file extension and capabilities of the engine.
    public nonisolated static let descriptor = DiagramEngineDescriptor(
        language: .color, displayName: "Color", engineVersion: engineVersion, upstreamVersion: "catalogue-r1",
        package: packageName, fenceNames: ["color"], fileExtensions: ["color.json"], sourceFormat: .json,
        maximumSourceLength: maximumSourceLength, supportsDarkAppearance: false)

    /// The registration to pass to `DiagramRegistry`.
    public nonisolated static var registrations: [DiagramRegistry.Registration] {
        [DiagramRegistry.Registration(descriptor: descriptor) { ColorDiagramEngine() }]
    }

    private var cache: [DiagramRequest: Result<DiagramArtwork, DiagramError>] = [:]
    private var cacheOrder: [DiagramRequest] = []
    /// The most results ``cached(_:)`` keeps.
    public var cacheLimit = 64

    /// Creates an engine with an empty cache.
    public init() {}

    /// Draws a request off the main actor and caches the result; transient
    /// failures are thrown but not cached.
    public func render(_ request: DiagramRequest) async throws -> DiagramArtwork {
        guard request.language == .color else { throw DiagramError.unsupportedLanguage(request.language) }
        if let cached = cache[request] { return try cached.get() }
        let result = await Task.detached(priority: Task.currentPriority) { Self.artwork(for: request) }.value
        try Task.checkCancellation()
        if case .failure(let error) = result, error.isTransient { throw error }
        store(result, for: request)
        return try result.get()
    }

    /// The cached result for a request, if one is kept.
    public func cached(_ request: DiagramRequest) -> Result<DiagramArtwork, DiagramError>? { cache[request] }

    /// Empties the cache.
    public func reset() {
        cache.removeAll()
        cacheOrder.removeAll()
    }

    private func store(_ result: Result<DiagramArtwork, DiagramError>, for request: DiagramRequest) {
        guard cacheLimit > 0 else { return }
        if cache.updateValue(result, forKey: request) == nil { cacheOrder.append(request) }
        while cacheOrder.count > cacheLimit { cache[cacheOrder.removeFirst()] = nil }
    }

    nonisolated static func isValidIDPrefix(_ s: String) -> Bool {
        guard let first = s.unicodeScalars.first, s.unicodeScalars.count <= 64, ("a"..."z").contains(first) || ("A"..."Z").contains(first) else { return false }
        return s.unicodeScalars.allSatisfy { ("a"..."z").contains($0) || ("A"..."Z").contains($0) || ("0"..."9").contains($0) || $0 == "-" || $0 == "_" }
    }

    /// The sheet in a document style. A colour with alpha counts as the opaque one.
    nonisolated static func sheet(for style: DiagramStyle?, finish: ColorFinish) throws(DiagramError) -> SheetColors? {
        guard let style, !style.isEmpty else { return nil }
        do { try style.validate() } catch let error as DiagramError { throw error } catch { throw .invalidOptions("\(error)") }
        return .styled(background: style.background?.hex, ink: style.ink?.hex, line: style.lineColor?.hex, finish: finish)
    }

    /// Resolves, lays out and draws a request as SVG on the calling thread. Every platform.
    ///
    /// - Parameters:
    ///   - finish: How the sheet is finished. A refined sheet is only as high as its content, at most the height of `chartSize`.
    ///   - showsNotes: Whether methods, sources and limits are in the drawing. When nil, only in a plain one.
    public nonisolated static func drawing(for request: DiagramRequest, finish: ColorFinish = .refined,
                                           showsNotes: Bool? = nil) throws(DiagramError) -> ColorDrawing {
        guard request.language == .color else { throw .unsupportedLanguage(request.language) }
        if let prefix = request.idPrefix, !isValidIDPrefix(prefix) {
            throw .invalidOptions("idPrefix must be 1 to 64 ASCII letters, digits, - or _, starting with a letter")
        }
        guard request.source.utf8.count <= maximumSourceLength else { throw .tooLong(limit: maximumSourceLength) }
        let sheet = try sheet(for: request.style, finish: finish)
        do throws(ColorGraphicsError) {
            let source = try ColorDiagramSource(json: request.source)
            var colorRequest = source.request
            if let size = request.chartSize {
                let f = colorRequest.frame
                colorRequest = try ColorRequest(profile: colorRequest.profile, input: colorRequest.input,
                                                frame: ColorFrame(width: size.width, height: size.height, unit: f.unit, padding: f.padding),
                                                parameters: colorRequest.parameters)
            }
            let scene = try ColorGraphicsEngine.scene(for: colorRequest, in: source.context, sheet: sheet, finish: finish, showsNotes: showsNotes)
            let svg = try SVGRenderer(idPrefix: (request.idPrefix ?? "cg") + "-").render(scene)
            return ColorDrawing(scene: scene, svg: svg)
        } catch {
            let first = error.diagnostics.first
            throw .parse(DiagramDiagnostic(message: first.map { "\($0.code.rawValue) at \($0.path.isEmpty ? "/" : $0.path): \($0.message)" } ?? error.description))
        }
    }

    /// SVG everywhere, PDF with CoreGraphics; elsewhere `DiagramError/engine(_:)`.
    public nonisolated static func artwork(for request: DiagramRequest) -> Result<DiagramArtwork, DiagramError> {
        do throws(DiagramError) {
            let drawing = try drawing(for: request)
            #if canImport(CoreGraphics) && canImport(CoreText)
            let pdf: Data
            do { pdf = try PDFRenderer().render(drawing.scene) } catch { throw DiagramError.engine("drawing the PDF: \(error)") }
            return .success(DiagramArtwork(language: .color, pdf: pdf, svg: drawing.svg, width: drawing.scene.width,
                                           height: drawing.scene.height, engineVersion: engineVersion))
            #else
            _ = drawing
            throw DiagramError.engine("PDF output needs CoreGraphics; use drawing(for:) for SVG")
            #endif
        } catch {
            return .failure(error)
        }
    }
}
