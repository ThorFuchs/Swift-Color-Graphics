// SPDX-License-Identifier: Apache-2.0

extension ColorRequest {
    static let swatchLabels: Set<LabelField> = [.id, .name, .hex, .rgb, .catalog, .entryID, .resolution]

    /// Label fields, each at most once, all from `allowed`.
    static func labels(_ r: JSONReader?, allowed: Set<LabelField>, default fallback: [LabelField]) throws(ColorGraphicsError) -> [LabelField] {
        guard let r else { return fallback }
        let fields = try enumerations(r, LabelField.self)
        if let bad = fields.firstIndex(where: { !allowed.contains($0) }) {
            throw ColorGraphicsError(.invalidValue, at: "\(r.path)/\(bad)", "label field \"\(fields[bad].rawValue)\" does not apply here")
        }
        return fields
    }

    static func unitInterval(_ r: JSONReader) throws(ColorGraphicsError) -> Double {
        let v = try r.number()
        guard v >= 0, v <= 1 else { throw r.fail(.invalidValue, "\(v) is outside 0…1") }
        return v
    }

    static func increasingPositions(_ r: JSONReader) throws(ColorGraphicsError) -> [Double] {
        var values: [Double] = []
        for item in try r.array(maximum: 256) {
            let v = try unitInterval(item)
            if let last = values.last, v <= last { throw item.fail(.invalidValue, "positions must be strictly increasing") }
            values.append(v)
        }
        return values
    }

    static func decodePathInput(_ r: JSONReader, kind: String) throws(ColorGraphicsError) -> ColorInput {
        switch kind {
        case "colorProportion":
            let o = try r.object(allowed: ["kind", "basis", "denominator", "entries", "residual"])
            let basis = try decodeBasis(o.required("basis"))
            var entries: [ProportionEntry] = []
            for e in try o.required("entries").array() {
                let eo = try e.object(allowed: ["swatch", "weight"])
                entries.append(ProportionEntry(swatch: try eo.required("swatch").identifier(), weight: try eo.required("weight").number()))
            }
            return .colorProportion(ProportionInput(basis: basis, denominator: try o.required("denominator").number(), entries: entries,
                                                    residual: try o.required("residual").number()))

        case "gradient":
            let o = try r.object(allowed: ["kind", "domain", "interpolation", "stops"])
            if let d = o.optional("domain") {
                let items = try d.array(maximum: 2)
                guard items.count == 2, try items[0].number() == 0, try items[1].number() == 1 else {
                    throw d.fail(.invalidValue, "only the domain [0, 1] is admitted")
                }
            }
            var stops: [GradientStopRef] = []
            for s in try o.required("stops").array(maximum: 64) {
                let so = try s.object(allowed: ["position", "swatch"])
                stops.append(GradientStopRef(position: try unitInterval(so.required("position")), swatch: try so.required("swatch").identifier()))
            }
            return .gradient(GradientInput(interpolation: try o.required("interpolation").enumeration(GradientInterpolation.self), stops: stops))

        case "grid":
            let o = try r.object(allowed: ["kind", "cells", "rowKeys", "columnKeys"])
            var cells: [[String?]] = []
            for row in try o.required("cells").array(maximum: 64) {
                var values: [String?] = []
                for cell in try row.array(maximum: 64) {
                    values.append(cell.value == .null ? nil : try cell.identifier())
                }
                cells.append(values)
            }
            return .grid(GridInput(cells: cells, rowKeys: try identifiers(o.required("rowKeys")),
                                   columnKeys: try identifiers(o.required("columnKeys"))))

        case "toneScale":
            let o = try r.object(allowed: ["kind", "family", "indexMeaning", "steps"])
            var steps: [ToneStep] = []
            for s in try o.required("steps").array() {
                let so = try s.object(allowed: ["index", "swatch"])
                steps.append(ToneStep(index: try so.required("index").number(), swatch: try so.required("swatch").identifier()))
            }
            return .toneScale(ToneScaleInput(family: try o.required("family").identifier(),
                                             indexMeaning: try o.required("indexMeaning").string(), steps: steps))

        case "hueWheel":
            let o = try r.object(allowed: ["kind", "swatches", "relations"])
            var relations: [HueRelation] = []
            for rel in try o.optional("relations")?.array() ?? [] {
                let ro = try rel.object(allowed: ["from", "to", "label"])
                relations.append(HueRelation(from: try ro.required("from").identifier(), to: try ro.required("to").identifier(),
                                             label: try ro.required("label").string()))
            }
            return .hueWheel(HueWheelInput(swatches: try identifiers(o.required("swatches")), relations: relations))

        default:
            let o = try r.object(allowed: ["kind", "model", "startHue", "spanDegrees", "saturation", "lightness", "sampling"])
            try model(o.required("model"))
            let sr = try o.required("sampling")
            let so = try sr.object(allowed: ["kind", "count", "endPolicy"])
            let sampling: HueSampling
            switch try so.required("kind").string() {
            case "discrete":
                let count = try so.required("count").integer()
                guard (2...360).contains(count) else { throw ColorGraphicsError(.invalidValue, at: "\(sr.path)/count", "count must be 2…360") }
                sampling = .discrete(count: count, endPolicy: try so.required("endPolicy").enumeration(EndPolicy.self))
            case "continuous":
                if let e = so.optional("endPolicy"), try e.enumeration(EndPolicy.self) != .includeBoth {
                    throw e.fail(.invalidValue, "a continuous interval includes both ends")
                }
                if so.has("count") { throw ColorGraphicsError(.invalidValue, at: "\(sr.path)/count", "a continuous interval has no count") }
                sampling = .continuous
            default:
                throw ColorGraphicsError(.invalidValue, at: "\(sr.path)/kind", "sampling is \"discrete\" or \"continuous\"")
            }
            return .hueSpectrum(HueSpectrumInput(startHue: try o.required("startHue").number(), spanDegrees: try o.required("spanDegrees").number(),
                                                 saturation: try unitInterval(o.required("saturation")),
                                                 lightness: try unitInterval(o.required("lightness")), sampling: sampling))
        }
    }

    /// Only the HSL coordinate model of encoded sRGB is admitted.
    static func model(_ r: JSONReader) throws(ColorGraphicsError) {
        let m = try r.string()
        guard m == "hsl-srgb" else { throw r.fail(.invalidValue, "coordinate model \"\(m)\" is not admitted; only hsl-srgb") }
    }

    static func decodeBasis(_ r: JSONReader) throws(ColorGraphicsError) -> ProportionBasis {
        guard case .object(let f) = r.value, case .string(let kind)? = f["kind"] else { throw r.fail(.missingField, "basis needs a \"kind\"") }
        switch kind {
        case "authorTarget":
            let o = try r.object(allowed: ["kind", "label"])
            return .authorTarget(label: try o.required("label").string())
        case "imagePopulation":
            let o = try r.object(allowed: ["kind", "imageID", "algorithm", "algorithmVersion", "region", "alphaPolicy", "sampling", "workingSpace"])
            let region = try o.required("region")
            let ro = try region.object(allowed: ["kind", "x", "y", "width", "height"])
            var regionText = try ro.required("kind").string()
            if regionText == "rect" {
                regionText = try [ro.required("x"), ro.required("y"), ro.required("width"), ro.required("height")]
                    .map { r throws(ColorGraphicsError) in String(try r.integer()) }.joined(separator: ",")
            } else if regionText != "fullImage" {
                throw region.fail(.invalidValue, "region is fullImage or rect")
            }
            let ao = try o.required("alphaPolicy").object(allowed: ["kind", "minimumAlpha"])
            guard try ao.required("kind").string() == "excludeTransparent" else {
                throw ColorGraphicsError(.invalidValue, at: "\(r.path)/alphaPolicy/kind", "only excludeTransparent is admitted")
            }
            let alpha = try ao.required("minimumAlpha").integer()
            guard (0...255).contains(alpha) else { throw ColorGraphicsError(.invalidValue, at: "\(r.path)/alphaPolicy/minimumAlpha", "0…255") }
            let so = try o.required("sampling").object(allowed: ["kind"])
            return .imagePopulation(ImagePopulation(imageID: try o.required("imageID").identifier(), algorithm: try o.required("algorithm").identifier(),
                                                    algorithmVersion: try o.required("algorithmVersion").identifier(), region: regionText,
                                                    minimumAlpha: alpha, sampling: try so.required("kind").identifier(),
                                                    workingSpace: try o.required("workingSpace").identifier()))
        default:
            throw ColorGraphicsError(.invalidValue, at: "\(r.path)/kind", "basis is authorTarget or imagePopulation")
        }
    }

    static func decodePathParameters(_ r: JSONReader, profile: ColorProfile) throws(ColorGraphicsError) -> ColorParameters {
        switch profile {
        case .proportionStrip:
            let o = try r.object(allowed: ["orientation", "labelFields", "showResidual"])
            return .proportionStrip(orientation: try o.optional("orientation")?.enumeration(Orientation.self) ?? .horizontal,
                                    labels: try labels(o.optional("labelFields"), allowed: swatchLabels.union([.share, .count]), default: [.name, .share]),
                                    showResidual: try o.optional("showResidual")?.bool() ?? true)
        case .gradientBar:
            let o = try r.object(allowed: ["orientation", "showStops", "parameterTicks"])
            return .gradientBar(orientation: try o.optional("orientation")?.enumeration(Orientation.self) ?? .horizontal,
                                showStops: try o.optional("showStops")?.bool() ?? true,
                                ticks: try o.optional("parameterTicks").map { r throws(ColorGraphicsError) in try increasingPositions(r) } ?? [0, 1])
        case .gradientSamples:
            let o = try r.object(allowed: ["sampleCount", "sampleRule", "labelFields", "orientation"])
            let countReader = try o.required("sampleCount")
            let count = try countReader.integer()
            guard (2...256).contains(count) else { throw countReader.fail(.invalidValue, "sampleCount must be 2…256") }
            var rule = SampleRule.uniformEndpoints
            if let rr = o.optional("sampleRule") {
                let ro = try rr.object(allowed: ["kind", "positions"])
                switch try ro.required("kind").string() {
                case "uniformEndpoints":
                    if ro.has("positions") { throw ColorGraphicsError(.invalidValue, at: "\(rr.path)/positions", "uniform samples take no positions") }
                case "explicit":
                    let pr = try ro.required("positions")
                    let positions = try increasingPositions(pr)
                    guard positions.count == count else { throw pr.fail(.invalidValue, "\(positions.count) positions for sampleCount \(count)") }
                    rule = .explicit(positions)
                default:
                    throw ColorGraphicsError(.invalidValue, at: "\(rr.path)/kind", "sampleRule is uniformEndpoints or explicit")
                }
            }
            return .gradientSamples(count: count, rule: rule,
                                    labels: try labels(o.optional("labelFields"), allowed: [.position, .hex, .rgb], default: [.position, .hex]),
                                    orientation: try o.optional("orientation")?.enumeration(Orientation.self) ?? .horizontal)
        case .grid:
            let o = try r.object(allowed: ["missingCellStyle", "labelFields"])
            if let m = o.optional("missingCellStyle"), try m.string() != "explicitHatch" {
                throw m.fail(.invalidValue, "missing cells are drawn as explicitHatch")
            }
            return .grid(labels: try labels(o.optional("labelFields"), allowed: swatchLabels, default: [.name]))
        case .toneScale:
            let o = try r.object(allowed: ["orientation", "labelFields"])
            return .toneScale(orientation: try o.optional("orientation")?.enumeration(Orientation.self) ?? .horizontal,
                              labels: try labels(o.optional("labelFields"), allowed: swatchLabels.union([.index]), default: [.index, .hex]))
        case .hueWheel:
            let o = try r.object(allowed: ["model", "radialPolicy", "neutralPolicy", "hueGuide", "labelFields"])
            if let m = o.optional("model") { try model(m) }
            return .hueWheel(radial: try o.optional("radialPolicy")?.enumeration(RadialPolicy.self) ?? .constantRing,
                             neutral: try o.optional("neutralPolicy")?.enumeration(NeutralPolicy.self) ?? .separateList,
                             hueGuide: try o.optional("hueGuide")?.bool() ?? false,
                             labels: try labels(o.optional("labelFields"), allowed: swatchLabels.union([.hue]), default: [.name]))
        default:
            let o = try r.object(allowed: ["layout", "labelFields", "showGuide"])
            return .hueSpectrum(layout: try o.optional("layout")?.enumeration(SpectrumLayout.self) ?? .swatchStrip,
                                labels: try labels(o.optional("labelFields"), allowed: [.hue, .hex, .rgb], default: [.hue]),
                                showGuide: try o.optional("showGuide")?.bool() ?? false)
        }
    }
}
