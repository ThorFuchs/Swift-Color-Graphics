// SPDX-License-Identifier: Apache-2.0
import ColorGraphicsCore
import ColorKit
import Foundation
import Testing

// CG01 gate: independent codec vectors, opacity/backdrop vectors, identity,
// strict decoding and reference failures.

func json(_ text: String) throws -> JSONValue { try JSONValue.parse(Data(text.utf8)) }

func expectError(_ code: ColorDiagnostic.Code, _ body: () throws -> Void) {
    do {
        try body()
        Issue.record("expected \(code.rawValue), got success")
    } catch let error as ColorGraphicsError {
        #expect(error.code == code, "\(error)")
    } catch {
        Issue.record("unexpected \(error)")
    }
}

@Suite struct CodecVectors {
    // Hand-computed: 0x1F = 31, 0x52 = 82, 0x87 = 135.
    @Test func hexToChannels() throws {
        let v = try SRGBCodec.encode(SRGBCodec.color(hex: "#1f5287"))
        #expect(v.bytes == [31, 82, 135])
        #expect(v.hex == "#1F5287")
        #expect(v.rgbText == "rgb(31, 82, 135)")
        for (got, want) in zip(v.components, [31.0 / 255, 82.0 / 255, 135.0 / 255]) { #expect(abs(got - want) < 1e-12) }
    }

    @Test func endpointsAreExact() throws {
        #expect(try SRGBCodec.encode(SRGBCodec.color(components: [0, 0, 0])).hex == "#000000")
        #expect(try SRGBCodec.encode(SRGBCodec.color(components: [1, 1, 1])).hex == "#FFFFFF")
        // Every 8-bit channel value survives the XYZ-D50 round trip of Swift-Color.
        for k in 0...255 {
            let c = Double(k) / 255
            #expect(try SRGBCodec.encode(SRGBCodec.color(components: [c, 0.5, 1 - c])).bytes[0] == UInt8(k))
        }
    }

    @Test func componentsOutsideTheCubeFail() {
        expectError(.invalidComponent) { _ = try SRGBCodec.color(components: [1.2, 0, 0]) }
        expectError(.invalidComponent) { _ = try SRGBCodec.color(components: [-0.01, 0, 0]) }
        expectError(.invalidComponent) { _ = try SRGBCodec.color(components: [0.1, 0.2]) }
        expectError(.invalidComponent) { _ = try SRGBCodec.color(components: [.nan, 0, 0]) }
        expectError(.invalidValue) { _ = try SRGBCodec.color(hex: "#12345") }
        expectError(.invalidValue) { _ = try SRGBCodec.color(hex: "#1F528780") }
    }

    @Test func wideGamutColourIsNotClamped() {
        // Display P3 pure red lies outside sRGB.
        expectError(.outOfGamut) { _ = try SRGBCodec.encode(Color(.displayP3, 1, 0, 0)) }
    }

    @Test func equalColoursKeepSeparateIdentity() throws {
        let a = Swatch(id: "a", name: "Ocean", value: .color(.srgb(0.1, 0.2, 0.3)))
        let b = Swatch(id: "b", name: "Editorial", value: .color(.srgb(0.1, 0.2, 0.3)))
        #expect(a != b)
        #expect(a.value == b.value)
    }
}

@Suite struct OpacityVectors {
    @Test func encodedSourceOver() throws {
        let p = try PaintPreview(color: .white, opacity: 0.5, backdrop: .black)
        // 0.5 · 1 + 0.5 · 0 = 0.5 → 127.5 → 128 (round half to even on 127.5 gives 128).
        #expect(try p.composite().bytes == [128, 128, 128])
    }

    @Test func linearSourceOver() throws {
        let p = try PaintPreview(color: .white, opacity: 0.5, backdrop: .black, compositing: .srgbLinear)
        // encode(0.5) = 1.055 · 0.5^(1/2.4) − 0.055 = 0.7353569830… → 187.5… → 188.
        let v = try p.composite()
        #expect(abs(v.components[0] - 0.735356983) < 1e-6)
        #expect(v.bytes == [188, 188, 188])
    }

    @Test func endpointsAndRange() throws {
        let ocean = try SRGBCodec.color(hex: "#1F5287")
        #expect(try PaintPreview(color: ocean, opacity: 1, backdrop: .white).composite().hex == "#1F5287")
        #expect(try PaintPreview(color: ocean, opacity: 0, backdrop: .white).composite().hex == "#FFFFFF")
        expectError(.invalidValue) { _ = try PaintPreview(color: ocean, opacity: 1.5, backdrop: .white) }
    }
}

@Suite struct ContextValidation {
    static let base = """
    {"swatches": [
      {"id": "ocean", "name": "Ocean", "color": {"space": "srgb", "components": [0.12156862745098039, 0.3215686274509804, 0.5294117647058824]},
       "source": {"kind": "author", "encoding": "hex-srgb", "text": "#1F5287"}},
      {"id": "ink", "color": {"space": "srgb", "components": [0, 0, 0]}},
      {"id": "special", "catalogRef": {"namespace": "x.ink", "edition": "1", "entryID": "S1"}, "resolution": "unavailable"}
    ],
    "roleSchemas": [{"id": "s", "version": 1, "roles": [
      {"id": "a", "label": "A", "required": true}, {"id": "b", "label": "B", "required": false}],
      "pairs": [{"foreground": "a", "background": "b"}]}],
    "roleModes": [{"id": "m", "schemaID": "s", "schemaVersion": 1, "bindings": {"a": {"swatch": "ocean"}, "b": {"aliasRole": "a"}}}]}
    """

    @Test func decodesTheBaseContext() throws {
        let c = try ColorContext.decode(json(Self.base))
        #expect(c.swatches.map(\.id) == ["ocean", "ink", "special"])
        guard case .reference(let ref, nil)? = c.swatch("special")?.value else { Issue.record("not a reference"); return }
        #expect(ref.entryID == "S1")
    }

    @Test func duplicateSwatchID() {
        let text = Self.base.replacingOccurrences(of: "\"id\": \"ink\"", with: "\"id\": \"ocean\"")
        expectError(.duplicateID) { _ = try ColorContext.decode(json(text)) }
    }

    @Test func hexSourceMustMatchComponents() {
        let text = Self.base.replacingOccurrences(of: "\"#1F5287\"", with: "\"#1F5288\"")
        expectError(.sourceMismatch) { _ = try ColorContext.decode(json(text)) }
    }

    @Test func unknownFieldIsRejected() {
        let text = Self.base.replacingOccurrences(of: "\"name\": \"Ocean\"", with: "\"name\": \"Ocean\", \"nickname\": \"O\"")
        expectError(.unknownField) { _ = try ColorContext.decode(json(text)) }
    }

    @Test func otherColourSpacesAreNotAdmitted() {
        let text = Self.base.replacingOccurrences(of: "\"space\": \"srgb\", \"components\": [0, 0, 0]", with: "\"space\": \"display-p3\", \"components\": [0, 0, 0]")
        expectError(.unsupportedColorSpace) { _ = try ColorContext.decode(json(text)) }
    }

    @Test func referenceWithoutStatedResolution() {
        let text = Self.base.replacingOccurrences(of: ", \"resolution\": \"unavailable\"", with: "")
        expectError(.missingField) { _ = try ColorContext.decode(json(text)) }
    }

    @Test func bindingToUnknownSwatchOrRole() {
        expectError(.unknownSwatch) {
            _ = try ColorContext.decode(json(Self.base.replacingOccurrences(of: "{\"swatch\": \"ocean\"}", with: "{\"swatch\": \"sea\"}")))
        }
        expectError(.unknownRole) {
            _ = try ColorContext.decode(json(Self.base.replacingOccurrences(of: "\"b\": {\"aliasRole\": \"a\"}", with: "\"c\": {\"aliasRole\": \"a\"}")))
        }
        expectError(.schemaMismatch) {
            _ = try ColorContext.decode(json(Self.base.replacingOccurrences(of: "\"schemaVersion\": 1", with: "\"schemaVersion\": 2")))
        }
    }

    @Test func pairNamesDeclaredRoles() {
        let text = Self.base.replacingOccurrences(of: "{\"foreground\": \"a\", \"background\": \"b\"}", with: "{\"foreground\": \"a\", \"background\": \"z\"}")
        expectError(.unknownRole) { _ = try ColorContext.decode(json(text)) }
    }
}

@Suite struct RequestDecoding {
    func request(_ text: String) throws -> ColorRequest { try ColorRequest.decode(json(text)) }

    @Test func defaultsAreExplicit() throws {
        let r = try request(#"{"schemaVersion": 1, "profile": "color-swatch", "input": {"kind": "swatch", "swatch": "ocean"}, "frame": {"width": 320, "height": 240}}"#)
        #expect(r.parameters == .swatch(labels: [.name, .hex], chipShape: .rectangle))
        #expect(r.frame.padding == 24 && r.frame.unit == .pt)
    }

    @Test func failures() {
        expectError(.unsupportedSchemaVersion) {
            _ = try request(#"{"schemaVersion": 2, "profile": "color-swatch", "input": {"kind": "swatch", "swatch": "o"}, "frame": {"width": 1, "height": 1}}"#)
        }
        expectError(.plannedProfile) {
            _ = try request(#"{"schemaVersion": 1, "profile": "color-vision-preview", "input": {"kind": "visionPreview"}, "frame": {"width": 100, "height": 100}}"#)
        }
        expectError(.unknownProfile) {
            _ = try request(#"{"schemaVersion": 1, "profile": "color-pie", "input": {"kind": "swatch", "swatch": "o"}, "frame": {"width": 100, "height": 100}}"#)
        }
        expectError(.inputKindMismatch) {
            _ = try request(#"{"schemaVersion": 1, "profile": "color-palette", "input": {"kind": "swatch", "swatch": "o"}, "frame": {"width": 100, "height": 100}}"#)
        }
        expectError(.invalidFrame) {
            _ = try request(#"{"schemaVersion": 1, "profile": "color-swatch", "input": {"kind": "swatch", "swatch": "o"}, "frame": {"width": 40, "height": 100, "padding": 20}}"#)
        }
        expectError(.invalidValue) {
            _ = try request(#"{"schemaVersion": 1, "profile": "color-swatch", "input": {"kind": "swatch", "swatch": "o"}, "frame": {"width": 100, "height": 100}, "parameters": {"chipShape": "circle"}}"#)
        }
        expectError(.unknownField) {
            _ = try request(#"{"schemaVersion": 1, "profile": "color-swatch", "input": {"kind": "swatch", "swatch": "o"}, "frame": {"width": 100, "height": 100}, "parameters": {"sortBy": "hue"}}"#)
        }
        expectError(.invalidValue) {
            _ = try request(#"{"schemaVersion": 1, "profile": "color-table", "input": {"kind": "colorTable", "swatches": ["o"]}, "frame": {"width": 100, "height": 100}, "parameters": {"pageSize": 0}}"#)
        }
    }
}
