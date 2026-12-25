// SPDX-License-Identifier: Apache-2.0
import ColorGraphicsCore
import Foundation

// Layouts of the refined finish that differ from the plain ones in more than measures.

extension ProportionBasis {
    var isMeasured: Bool { if case .imagePopulation = self { true } else { false } }

    var label: String {
        switch self {
        case .authorTarget(let label): label
        case .imagePopulation(let i): i.imageID
        }
    }
}

extension Layout {
    typealias Share = (swatch: ResolvedSwatch?, part: Double, lines: [LabelLine], id: String, title: String, meta: [SceneGroup.Metadata])

    /// One bar with hairline gaps. The names stand below their parts, or in a key when one of them does not fit there.
    mutating func refinedShares(_ shares: [Share], top y: Double) throws(ColorGraphicsError) {
        let room = height - (y - top), between = 2.0, barH = min(64, room - 60)
        guard barH >= 24 else { throw overflow("the proportion strip") }
        let texts = compact(shares.map(\.lines), width: 0)
        let inPlace = zip(shares, texts).allSatisfy { share, lines in
            lines.allSatisfy { Style.width(of: $0.text, size: $0.size, bold: $0.bold) <= share.part * width - 10 }
        }
        let widest = texts.flatMap { $0 }.map { Style.width(of: $0.text, size: $0.size, bold: $0.bold) }.max() ?? 0
        let columns = max(1, min(shares.count, Int((width + 16) / (min(widest, 200) + 22 + 16))))
        let columnW = (width + 16) / Double(columns) - 16
        let blockH = texts.map(Self.blockHeight).max() ?? 0
        let rows = inPlace ? 1 : (shares.count + columns - 1) / columns
        guard barH + 12 + Double(rows) * (blockH + 10) - 10 <= room else { throw overflow("the names of \(shares.count) parts") }
        var x = left
        for (i, s) in shares.enumerated() {
            let w = s.part * width
            var children: [SceneElement] = []
            chip(s.swatch, x: x, y: y, width: max(1, w - (i == shares.count - 1 ? 0 : between)), height: barH, radius: 6, missingText: "", into: &children)
            if inPlace {
                _ = labelBlock(texts[i], x: x + 2, top: y + barH + 10, maxWidth: w, into: &children)
            } else {
                let kx = left + Double(i % columns) * (columnW + 16), ky = y + barH + 14 + Double(i / columns) * (blockH + 10)
                chip(s.swatch, x: kx, y: ky + 2, width: 14, height: 14, radius: 4, missingText: "", into: &children)
                _ = labelBlock(texts[i], x: kx + 22, top: ky, maxWidth: columnW - 22, into: &children)
            }
            summary.append(s.title)
            group(s.id, title: s.title, metadata: s.meta, children: children)
            x += w
        }
    }

    /// The colours on or inside a slim hue ring. The names stand around the ring, so none covers a colour or another name.
    mutating func refinedHueWheel(entries: [HueEntry], relations: [HueRelation], radial: RadialPolicy, neutral: NeutralPolicy,
                                  hueGuide: Bool, labels: [LabelField]) throws(ColorGraphicsError) {
        let neutrals = entries.filter { $0.hsl.hue == nil }
        let aside = neutral == .separateList ? neutrals : []
        func block(_ e: HueEntry) -> [LabelLine] {
            lines(labels.map { $0 == .hue ? (e.hsl.hue.map(hueText) ?? "No hue") : e.swatch.text($0) })
        }
        func widest(_ list: [HueEntry]) -> Double {
            list.flatMap(block).map { Style.width(of: $0.text, size: $0.size, bold: $0.bold) }.max() ?? 0
        }
        let listW = aside.isEmpty ? 0 : min(200, max(widest(aside) + 46, 110))
        let onWheel = entries.filter { $0.hsl.hue != nil || neutral == .center }
        let areaW = width - (listW > 0 ? listW + 24 : 0)
        let ring = 8.0, dot = 11.0, reach = 24.0
        let labelW = min(widest(onWheel), areaW * 0.28)
        let radius = min((height - 2 * ring) / 2 - ring, areaW / 2 - labelW - reach - ring).rounded(.down)
        guard radius >= 60 else { throw overflow("the hue wheel") }
        let cx = left + areaW / 2, cy = top + radius + ring + 4, middle = radius + ring / 2

        // Where every colour stands.
        var placed: [(entry: HueEntry, x: Double, y: Double, right: Bool)] = []
        var centred = 0
        for e in onWheel {
            if let hue = e.hsl.hue {
                let p = Self.polar(cx, cy, radial == .constantRing ? middle : middle * e.hsl.saturation, hue)
                placed.append((e, p.x, p.y, sin(hue * .pi / 180) >= 0))
            } else {
                let x = cx + (Double(centred) - Double(neutrals.count - 1) / 2) * (2 * dot + 6)
                centred += 1
                placed.append((e, x, cy, true))
            }
        }
        if hueGuide {
            var guide: [SceneElement] = []
            let steps = 120
            for k in 0..<steps {
                let a0 = Double(k) * 360 / Double(steps), a1 = a0 + 360 / Double(steps)
                let c = HSLCoordinates.encodedSRGB(hue: a0 + 180 / Double(steps), saturation: 1, lightness: 0.5)
                let hex = SRGBCodec.value(color: .srgb(c[0], c[1], c[2]), components: c).hex
                guide.append(.path(ScenePath(commands: Self.sector(cx, cy, radius, radius + ring, a0, min(a1 + 0.4, 360)), fill: .color(hex), stroke: nil)))
            }
            for a in stride(from: 0.0, to: 360, by: 90) {
                let p = Self.polar(cx, cy, radius - 18, a)
                guard !placed.contains(where: { hypot($0.x - p.x, $0.y - p.y) < dot + 14 }) else { continue }
                guide.append(text(formatNumber(a) + "°", x: p.x, baseline: p.y + 4, size: 11, color: Style.muted, anchor: .middle))
            }
            elements.append(.group(SceneGroup(id: uniqueID("hue-guide"), title: "Hue guide: HSL hue at saturation 1, lightness 0.5; 0° at the top, clockwise",
                                              metadata: [.init("model", "hsl-srgb"), .init("angle-convention", "0-top-clockwise")], children: guide)))
            diagnostics.append(ColorDiagnostic(.note, .gradientApproximation, at: "/parameters/hueGuide", "hue guide drawn as \(steps) sectors of 3°"))
        } else {
            elements.append(.circle(SceneCircle(cx: cx, cy: cy, r: middle, fill: .none, stroke: SceneStroke(color: Style.rule))))
        }

        // Relations below the dots, their labels where nothing else stands.
        var taken = placed.map { (x0: $0.x - dot, x1: $0.x + dot, y0: $0.y - dot, y1: $0.y + dot) }
        var names: [(Int, SceneElement)] = []
        for (i, r) in relations.enumerated() {
            guard let a = placed.first(where: { $0.entry.swatch.swatch.id == r.from }), let b = placed.first(where: { $0.entry.swatch.swatch.id == r.to }) else {
                throw ColorGraphicsError(.invalidValue, at: "/input/relations/\(i)", "a relation in the separate neutral list has no position on the wheel")
            }
            let w = min(Style.width(of: r.label, size: 12), radius)
            func box(_ t: Double) -> (x0: Double, x1: Double, y0: Double, y1: Double) {
                let x = a.x + (b.x - a.x) * t, y = a.y + (b.y - a.y) * t
                return (x - w / 2 - 4, x + w / 2 + 4, y - 9, y + 9)
            }
            let free = [0.5, 0.4, 0.6, 0.3, 0.7, 0.2, 0.8].map(box).first { c in
                !taken.contains { $0.x0 < c.x1 && c.x0 < $0.x1 && $0.y0 < c.y1 && c.y0 < $0.y1 }
            } ?? box(0.5)
            taken.append(free)
            var name = text(r.label, x: (free.x0 + free.x1) / 2, baseline: (free.y0 + free.y1) / 2 + 4, size: 12, anchor: .middle, maxWidth: w + 1)
            if case .text(var t) = name { t.halo = true; name = .text(t) }
            let title = "Relation \(r.from) – \(r.to): \(r.label)"
            summary.append(title)
            elements.append(.line(SceneLine(x1: a.x, y1: a.y, x2: b.x, y2: b.y, stroke: SceneStroke(color: Style.muted, opacity: 0.7))))
            names.append((i, name))
        }

        // Names in reading order down each side, moved apart where they would touch.
        var tops = placed.map { $0.y - Self.blockHeight(block($0.entry)) / 2 }
        for right in [false, true] {
            let order = placed.indices.filter { placed[$0].right == right }.sorted { placed[$0].y < placed[$1].y }
            func h(_ k: Int) -> Double { Self.blockHeight(block(placed[k].entry)) + 6 }
            for (a, b) in zip(order, order.dropFirst()) { tops[b] = max(tops[b], tops[a] + h(a)) }
            let bottom = top + height
            if let last = order.last {
                tops[last] = min(tops[last], bottom - h(last) + 6)
                for (a, b) in zip(order, order.dropFirst()).reversed() { tops[a] = min(tops[a], tops[b] - h(a)) }
                guard tops[order[0]] >= top - 14 else { throw overflow("the names of the hue wheel") }
            }
        }
        for (i, p) in placed.enumerated() {
            let text0 = block(p.entry), h = Self.blockHeight(text0), sign = p.right ? 1.0 : -1
            let ly = tops[i] + h / 2, outer = radius + ring
            // The edge of the ring beside the whole name.
            let near = max(0, abs(ly - cy) - h / 2)
            let edge = near < outer ? (outer * outer - near * near).squareRoot() : 0
            let lx = max(edge + reach - 8, (p.x - cx) * sign + dot + 10) * sign + cx
            var children: [SceneElement] = []
            let start = (x: p.x + sign * (dot + 2), y: p.y), end = (x: lx - sign * 5, y: ly)
            if (end.x - start.x) * sign > 4 || abs(end.y - start.y) > 4 {
                children.append(.line(SceneLine(x1: start.x, y1: start.y, x2: end.x, y2: end.y, stroke: SceneStroke(color: Style.muted, opacity: 0.6))))
            }
            children.append(.circle(SceneCircle(cx: p.x, cy: p.y, r: dot + 1.5, fill: .color(SheetColors.current.background), stroke: nil)))
            children.append(.circle(SceneCircle(cx: p.x, cy: p.y, r: dot, fill: .color(p.entry.swatch.appearance.value!.hex), stroke: Style.chipStroke)))
            var y = tops[i]
            for line in text0 {
                children.append(text(line.text, x: lx, baseline: y + line.size * 0.95, size: line.size, bold: line.bold, color: line.color,
                                     anchor: p.right ? .start : .end, maxWidth: max(40, p.right ? left + areaW - lx : lx - left)))
                y += Style.lineHeight(line.size)
            }
            var meta = metadata(p.entry.swatch)
            if let hue = p.entry.hsl.hue {
                meta += [.init("hsl-hue", formatNumber(hue, digits: 3)), .init("hsl-saturation", formatNumber(p.entry.hsl.saturation, digits: 4)),
                         .init("hsl-lightness", formatNumber(p.entry.hsl.lightness, digits: 4))]
            } else {
                meta.append(.init("hsl-hue", "none"))
            }
            let title = describe(p.entry.swatch) + (p.entry.hsl.hue.map { " at hue \(hueText($0))" } ?? " (no hue)")
            summary.append(title)
            group("hue-\(p.entry.swatch.swatch.id)", title: title, metadata: meta, children: children)
        }
        for (i, name) in names {
            let r = relations[i]
            group("relation-\(i + 1)", title: "Relation \(r.from) – \(r.to): \(r.label)",
                  metadata: [.init("from", r.from), .init("to", r.to), .init("note", "author annotation, not a harmony claim")], children: [name])
        }
        guard !aside.isEmpty else { return }
        let x = left + width - listW
        elements.append(text("No hue", x: x, baseline: top + 14, size: Style.secondarySize, color: Style.muted, maxWidth: listW))
        var y = top + 26
        for e in aside {
            var children: [SceneElement] = []
            chip(e.swatch, x: x, y: y, width: 36, height: 36, radius: 8, into: &children)
            let text0 = block(e)
            _ = labelBlock(text0, x: x + 46, top: y + (36 - Self.blockHeight(text0)) / 2, maxWidth: listW - 46, into: &children)
            let title = describe(e.swatch) + " (no hue)"
            summary.append(title)
            group("neutral-\(e.swatch.swatch.id)", title: title, metadata: metadata(e.swatch) + [.init("hsl-hue", "none")], children: children)
            y += 46
        }
        guard y <= top + height + 10 else { throw overflow("the neutral list") }
    }
}
