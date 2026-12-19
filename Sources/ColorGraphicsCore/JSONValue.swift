// SPDX-License-Identifier: Apache-2.0
import Foundation

/// A decoded JSON document, kept as data until a strict reader types it.
public enum JSONValue: Hashable, Sendable {
    case null
    case bool(Bool)
    case number(Double)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    /// Parses JSON text. Reports malformed JSON as ``ColorDiagnostic/Code/invalidJSON``.
    public static func parse(_ data: Data) throws(ColorGraphicsError) -> JSONValue {
        do {
            return try JSONDecoder().decode(JSONValue.self, from: data)
        } catch {
            throw ColorGraphicsError(.invalidJSON, at: "", "the input is not valid JSON")
        }
    }
}

extension JSONValue: Decodable {
    public init(from decoder: any Decoder) throws {
        if var array = try? decoder.unkeyedContainer() {
            var values: [JSONValue] = []
            while !array.isAtEnd { values.append(try array.decode(JSONValue.self)) }
            self = .array(values)
            return
        }
        if let object = try? decoder.container(keyedBy: AnyKey.self) {
            var values: [String: JSONValue] = [:]
            for key in object.allKeys { values[key.stringValue] = try object.decode(JSONValue.self, forKey: key) }
            self = .object(values)
            return
        }
        let single = try decoder.singleValueContainer()
        if single.decodeNil() { self = .null }
        else if let b = try? single.decode(Bool.self) { self = .bool(b) }
        else if let n = try? single.decode(Double.self) { self = .number(n) }
        else { self = .string(try single.decode(String.self)) }
    }

    private struct AnyKey: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
    }
}

/// Typed, strict access to a JSON value with paths for diagnostics.
struct JSONReader {
    let value: JSONValue
    let path: String

    init(_ value: JSONValue, at path: String) {
        self.value = value
        self.path = path
    }

    func fail(_ code: ColorDiagnostic.Code, _ message: String) -> ColorGraphicsError {
        ColorGraphicsError(code, at: path, message)
    }

    func string() throws(ColorGraphicsError) -> String {
        guard case .string(let s) = value else { throw fail(.invalidValue, "expected a string") }
        guard s.unicodeScalars.count <= ColorGraphicsLimits.maximumTextLength else {
            throw fail(.limitExceeded, "text longer than \(ColorGraphicsLimits.maximumTextLength) characters")
        }
        return s
    }

    /// A non-empty identifier without control characters.
    func identifier() throws(ColorGraphicsError) -> String {
        let s = try string()
        guard !s.isEmpty, !s.unicodeScalars.contains(where: { $0.properties.generalCategory == .control }) else {
            throw fail(.invalidValue, "expected a non-empty identifier")
        }
        return s
    }

    func number() throws(ColorGraphicsError) -> Double {
        guard case .number(let n) = value, n.isFinite else { throw fail(.invalidValue, "expected a finite number") }
        return n
    }

    func integer() throws(ColorGraphicsError) -> Int {
        let n = try number()
        guard n == n.rounded(), abs(n) < 1e9 else { throw fail(.invalidValue, "expected an integer") }
        return Int(n)
    }

    func bool() throws(ColorGraphicsError) -> Bool {
        guard case .bool(let b) = value else { throw fail(.invalidValue, "expected true or false") }
        return b
    }

    func array(maximum: Int = ColorGraphicsLimits.maximumEntries) throws(ColorGraphicsError) -> [JSONReader] {
        guard case .array(let items) = value else { throw fail(.invalidValue, "expected an array") }
        guard items.count <= maximum else { throw fail(.limitExceeded, "more than \(maximum) entries") }
        return items.enumerated().map { JSONReader($0.element, at: "\(path)/\($0.offset)") }
    }

    func enumeration<E: RawRepresentable>(_: E.Type) throws(ColorGraphicsError) -> E where E.RawValue == String {
        let s = try string()
        guard let e = E(rawValue: s) else { throw fail(.invalidValue, "unknown value \"\(s)\"") }
        return e
    }

    /// The object's fields; any key outside `allowed` is an error.
    func object(allowed: Set<String>) throws(ColorGraphicsError) -> JSONObject {
        guard case .object(let fields) = value else { throw fail(.invalidValue, "expected an object") }
        if let unknown = fields.keys.sorted().first(where: { !allowed.contains($0) }) {
            throw ColorGraphicsError(.unknownField, at: "\(path)/\(unknown)", "unknown field \"\(unknown)\"")
        }
        return JSONObject(fields: fields, path: path)
    }

    /// An object whose keys are data (such as role IDs), in sorted key order.
    func map() throws(ColorGraphicsError) -> [(key: String, value: JSONReader)] {
        guard case .object(let fields) = value else { throw fail(.invalidValue, "expected an object") }
        guard fields.count <= ColorGraphicsLimits.maximumEntries else {
            throw fail(.limitExceeded, "more than \(ColorGraphicsLimits.maximumEntries) entries")
        }
        return fields.keys.sorted().map { ($0, JSONReader(fields[$0]!, at: "\(path)/\($0)")) }
    }
}

struct JSONObject {
    let fields: [String: JSONValue]
    let path: String

    func has(_ key: String) -> Bool { fields[key] != nil }

    func optional(_ key: String) -> JSONReader? {
        guard let v = fields[key] else { return nil }
        return JSONReader(v, at: "\(path)/\(key)")
    }

    func required(_ key: String) throws(ColorGraphicsError) -> JSONReader {
        guard let r = optional(key) else {
            throw ColorGraphicsError(.missingField, at: "\(path)/\(key)", "missing field \"\(key)\"")
        }
        return r
    }
}
