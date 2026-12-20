// SPDX-License-Identifier: Apache-2.0

// CG03B: bounded image input and palette extraction (Design/Derived-Inputs-R1.md §1).

/// One RGBA8 pixel in encoded sRGB.
public struct RGBA8: Hashable, Sendable, Comparable {
    public var r, g, b, a: UInt8

    public init(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8 = 255) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }

    /// The colour key without alpha.
    public var rgb: RGB8 { RGB8(r, g, b) }

    public static func < (x: RGBA8, y: RGBA8) -> Bool { (x.r, x.g, x.b, x.a) < (y.r, y.g, y.b, y.a) }
}

/// An 8-bit sRGB colour key. Ordered lexicographically (R, G, B) for ties.
public struct RGB8: Hashable, Sendable, Comparable {
    public var r, g, b: UInt8

    public init(_ r: UInt8, _ g: UInt8, _ b: UInt8) {
        self.r = r; self.g = g; self.b = b
    }

    public var hex: String {
        "#" + [r, g, b].map { v in
            let s = String(v, radix: 16, uppercase: true)
            return s.count == 1 ? "0" + s : s
        }.joined()
    }

    public subscript(channel: Int) -> UInt8 { channel == 0 ? r : channel == 1 ? g : b }

    public static func < (x: RGB8, y: RGB8) -> Bool { (x.r, x.g, x.b) < (y.r, y.g, y.b) }

    /// The colour, via the engine's sRGB codec.
    public func value() throws(ColorGraphicsError) -> SRGBValue {
        try SRGBCodec.encode(SRGBCodec.color(components: [Double(r) / 255, Double(g) / 255, Double(b) / 255]))
    }
}

/// Decoded, already oriented sRGB RGBA8 pixels bound by the host. The
/// engine never fetches or decodes files; a host decodes under its own
/// image policy and binds the pixels.
public struct BoundImage: Hashable, Sendable, Identifiable {
    /// The most pixels an image may hold.
    public static let maximumPixels = 1 << 20

    public let id: String
    public let width: Int
    public let height: Int
    /// Row-major, `width × height` pixels.
    public let pixels: [RGBA8]
    public let source: String?

    public init(id: String, width: Int, height: Int, pixels: [RGBA8], source: String? = nil) throws(ColorGraphicsError) {
        guard width > 0, height > 0, width * height <= Self.maximumPixels else {
            throw ColorGraphicsError(.limitExceeded, at: "/images/\(id)", "an image is 1 to \(Self.maximumPixels) pixels")
        }
        guard pixels.count == width * height else {
            throw ColorGraphicsError(.invalidValue, at: "/images/\(id)/pixels", "\(pixels.count) pixels for \(width)×\(height)")
        }
        self.id = id
        self.width = width
        self.height = height
        self.pixels = pixels
        self.source = source
    }

    public subscript(x: Int, y: Int) -> RGBA8 { pixels[y * width + x] }

    /// Decodes the fixture form: `kind: syntheticRGBA8`, `encoding: srgb-rgba8-hex`, rows of `#RRGGBBAA`.
    static func decode(_ r: JSONReader) throws(ColorGraphicsError) -> BoundImage {
        let o = try r.object(allowed: ["id", "kind", "width", "height", "encoding", "pixels", "source"])
        guard try o.required("kind").string() == "syntheticRGBA8", try o.required("encoding").string() == "srgb-rgba8-hex" else {
            throw r.fail(.invalidValue, "only bound srgb-rgba8-hex pixel arrays are admitted; decode files on the host")
        }
        let id = try o.required("id").identifier()
        let width = try o.required("width").integer(), height = try o.required("height").integer()
        guard width > 0, height > 0, width * height <= maximumPixels else {
            throw r.fail(.limitExceeded, "an image is 1 to \(maximumPixels) pixels")
        }
        var pixels: [RGBA8] = []
        let rows = try o.required("pixels").array(maximum: height)
        guard rows.count == height else { throw r.fail(.invalidValue, "\(rows.count) rows for height \(height)") }
        for row in rows {
            let cells = try row.array(maximum: width)
            guard cells.count == width else { throw row.fail(.invalidValue, "\(cells.count) pixels for width \(width)") }
            for cell in cells {
                let s = try cell.string()
                let digits = s.hasPrefix("#") ? s.dropFirst() : Substring(s)
                guard digits.count == 8, let v = UInt32(digits, radix: 16) else { throw cell.fail(.invalidValue, "\"\(s)\" is not #RRGGBBAA") }
                pixels.append(RGBA8(UInt8(v >> 24), UInt8((v >> 16) & 0xFF), UInt8((v >> 8) & 0xFF), UInt8(v & 0xFF)))
            }
        }
        return try BoundImage(id: id, width: width, height: height, pixels: pixels, source: try o.optional("source")?.string())
    }
}

/// A half-open pixel rectangle in oriented image coordinates.
public struct PixelRegion: Hashable, Sendable {
    public var x, y, width, height: Int

    public init(x: Int, y: Int, width: Int, height: Int) {
        self.x = x; self.y = y; self.width = width; self.height = height
    }

    public var text: String { "x \(x), y \(y), \(width)×\(height)" }
}

public enum PaletteAlgorithm: String, Hashable, Sendable, CaseIterable {
    /// Exact frequency of each RGB8 value.
    case histogramRGB8
    /// Deterministic weighted median cut on the RGB8 histogram (candidate-1, pinned below).
    case medianCutRGB8
}

/// How a palette is extracted. Every choice is explicit and recorded.
public struct PaletteExtraction: Hashable, Sendable {
    public static let admittedVersion = "candidate-1"

    public var algorithm: PaletteAlgorithm
    public var maxColors: Int
    /// nil is the full image.
    public var region: PixelRegion?
    /// Pixels with alpha below this, and every pixel with alpha 0, are excluded.
    public var minimumAlpha: Int

    public init(algorithm: PaletteAlgorithm, maxColors: Int, region: PixelRegion? = nil, minimumAlpha: Int = 255) {
        self.algorithm = algorithm
        self.maxColors = maxColors
        self.region = region
        self.minimumAlpha = minimumAlpha
    }

    public var regionText: String { region?.text ?? "full image" }
}

/// One extracted colour with the population it stands for.
public struct ExtractedColor: Hashable, Sendable {
    /// 1-based rank by population.
    public let rank: Int
    public let rgb: RGB8
    public let value: SRGBValue
    /// Exact pixel frequency (histogram) or cluster population (median cut).
    public let count: Int
    /// For median cut: how many distinct RGB8 values the cluster holds.
    public let members: Int
}

public struct PaletteExtractionResult: Hashable, Sendable {
    public let imageID: String
    public let extraction: PaletteExtraction
    /// The analysed rectangle, resolved.
    public let region: PixelRegion
    public let eligibleCount: Int
    public let excludedCount: Int
    public let colors: [ExtractedColor]
    /// Eligible samples not represented by a shown colour.
    public let residualCount: Int
    /// What `count` means, for labels and metadata.
    public var populationMeaning: String {
        extraction.algorithm == .histogramRGB8 ? "exact pixel frequency" : "cluster population"
    }
}

public enum PaletteExtractor {
    /// The eligible pixels' RGB8 histogram, in deterministic order (count
    /// descending, then RGB ascending), and the excluded count.
    public static func histogram(_ image: BoundImage, region: PixelRegion?, minimumAlpha: Int) throws(ColorGraphicsError) -> (entries: [(rgb: RGB8, count: Int)], excluded: Int, region: PixelRegion) {
        let r = region ?? PixelRegion(x: 0, y: 0, width: image.width, height: image.height)
        guard r.x >= 0, r.y >= 0, r.width > 0, r.height > 0, r.x + r.width <= image.width, r.y + r.height <= image.height else {
            throw ColorGraphicsError(.invalidValue, at: "/input/extraction/region", "region \(r.text) is outside the \(image.width)×\(image.height) image")
        }
        guard (0...255).contains(minimumAlpha) else {
            throw ColorGraphicsError(.invalidValue, at: "/input/extraction/alphaPolicy/minimumAlpha", "minimumAlpha is 0…255")
        }
        var counts: [RGB8: Int] = [:]
        var excluded = 0
        for y in r.y..<(r.y + r.height) {
            for x in r.x..<(r.x + r.width) {
                let p = image[x, y]
                // Alpha 0 never contributes, whatever the threshold: its RGB bytes are hidden.
                if p.a == 0 || Int(p.a) < minimumAlpha { excluded += 1; continue }
                counts[p.rgb, default: 0] += 1
            }
        }
        let entries = counts.map { (rgb: $0.key, count: $0.value) }.sorted { $0.count != $1.count ? $0.count > $1.count : $0.rgb < $1.rgb }
        return (entries, excluded, r)
    }

    public static func extract(_ image: BoundImage, _ e: PaletteExtraction) throws(ColorGraphicsError) -> PaletteExtractionResult {
        guard (1...64).contains(e.maxColors) else {
            throw ColorGraphicsError(.invalidValue, at: "/input/extraction/maxColors", "maxColors is 1…64")
        }
        let h = try histogram(image, region: e.region, minimumAlpha: e.minimumAlpha)
        let eligible = h.entries.reduce(0) { $0 + $1.count }
        guard eligible > 0 else {
            throw ColorGraphicsError(.emptyPopulation, at: "/input/extraction", "no eligible pixels in \(h.region.text) of \(image.id); nothing to extract")
        }
        var colors: [ExtractedColor] = []
        switch e.algorithm {
        case .histogramRGB8:
            for (i, entry) in h.entries.prefix(e.maxColors).enumerated() {
                colors.append(ExtractedColor(rank: i + 1, rgb: entry.rgb, value: try entry.rgb.value(), count: entry.count, members: 1))
            }
        case .medianCutRGB8:
            let clusters = medianCut(h.entries, maxColors: e.maxColors)
            for (i, c) in clusters.enumerated() {
                colors.append(ExtractedColor(rank: i + 1, rgb: c.representative, value: try c.representative.value(), count: c.count, members: c.members))
            }
        }
        let shown = colors.reduce(0) { $0 + $1.count }
        return PaletteExtractionResult(imageID: image.id, extraction: e, region: h.region, eligibleCount: eligible,
                                       excludedCount: h.excluded, colors: colors, residualCount: eligible - shown)
    }

    /// Weighted median cut, candidate-1. Pinned definition:
    /// 1. One bucket holds the histogram. While there are fewer than
    ///    `maxColors` buckets, split the bucket with the largest
    ///    population × channel extent among buckets with two or more
    ///    values (ties: earliest bucket).
    /// 2. Split along the channel with the largest extent (ties R, G, B),
    ///    entries ordered by that channel, then by RGB.
    /// 3. The lower part is the shortest prefix holding at least half the
    ///    population, kept to 1…n−1 entries; it stays in place, the upper
    ///    part follows it.
    /// 4. A representative is the population-weighted mean per channel,
    ///    rounded half to even. Clusters are ranked by population, then RGB.
    /// Representatives are synthesised: a cluster's count is its assigned
    /// population, not the frequency of the representative value.
    static func medianCut(_ entries: [(rgb: RGB8, count: Int)], maxColors: Int) -> [(representative: RGB8, count: Int, members: Int)] {
        typealias Entry = (rgb: RGB8, count: Int)
        func population(_ b: [Entry]) -> Int { b.reduce(0) { $0 + $1.count } }
        func extent(_ b: [Entry], _ c: Int) -> Int {
            let v = b.map { Int($0.rgb[c]) }
            return v.max()! - v.min()!
        }
        var buckets: [[Entry]] = [entries]
        while buckets.count < maxColors {
            var best: (index: Int, priority: Int)?
            for (i, b) in buckets.enumerated() where b.count >= 2 {
                let p = population(b) * (0..<3).map { extent(b, $0) }.max()!
                if best == nil || p > best!.priority { best = (i, p) }
            }
            guard let chosen = best else { break }
            let bucket = buckets[chosen.index]
            let extents = (0..<3).map { extent(bucket, $0) }
            let axis = extents.firstIndex(of: extents.max()!)!
            let sorted = bucket.sorted { $0.rgb[axis] != $1.rgb[axis] ? $0.rgb[axis] < $1.rgb[axis] : $0.rgb < $1.rgb }
            let total = population(sorted)
            var cumulative = 0, k = sorted.count - 1
            for (i, e) in sorted.enumerated() {
                cumulative += e.count
                if 2 * cumulative >= total { k = i + 1; break }
            }
            k = min(max(k, 1), sorted.count - 1)
            buckets[chosen.index] = Array(sorted[..<k])
            buckets.insert(Array(sorted[k...]), at: chosen.index + 1)
        }
        func mean(_ b: [Entry], _ c: Int) -> UInt8 {
            let total = population(b)
            let sum = b.reduce(0) { $0 + Int($1.rgb[c]) * $1.count }
            // Exact rational sum / total, rounded half to even.
            let q = sum / total, r = sum % total
            let up = 2 * r > total || (2 * r == total && q % 2 == 1)
            return UInt8(q + (up ? 1 : 0))
        }
        return buckets.map { b in (RGB8(mean(b, 0), mean(b, 1), mean(b, 2)), population(b), b.count) }
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
    }
}
