// 생성 코덱에 그대로 넣는 런타임 코드. JSON writer·값·파서와 Foundation 타입 보조 함수.

let runtimeJSONHelpers = #"""
enum BridgeJSONError: Error {
    case invalidJSON
    case expectedObject(String)
    case expectedString(String)
    case expectedNumber(String)
    case expectedBool(String)
    case expectedArray(String)
    case missingField(String)
    case unknownCase(String)
    case invalidValue(String)
}

private struct BridgeJSONWriter {
    var result: String = ""

    mutating func beginObject() { result.append("{") }
    mutating func endObject() { result.append("}") }

    mutating func key(_ name: String, isFirst: Bool) {
        if !isFirst { result.append(",") }
        writeString(name)
        result.append(":")
    }

    mutating func writeNull() { result.append("null") }
    mutating func writeBool(_ v: Bool) { result.append(v ? "true" : "false") }
    mutating func writeInt(_ v: Int) { result.append(String(v)) }
    mutating func writeInt64(_ v: Int64) { result.append(String(v)) }
    mutating func writeInteger<T: FixedWidthInteger>(_ v: T) { result.append(String(v)) }
    mutating func writeDouble(_ v: Double) { result.append(String(v)) }

    mutating func writeString(_ s: String) {
        result.append("\"")
        for scalar in s.unicodeScalars {
            switch scalar.value {
            case 0x22: result.append("\\\"")
            case 0x5C: result.append("\\\\")
            case 0x08: result.append("\\b")
            case 0x0C: result.append("\\f")
            case 0x0A: result.append("\\n")
            case 0x0D: result.append("\\r")
            case 0x09: result.append("\\t")
            case 0x00..<0x20:
                let hex = String(scalar.value, radix: 16)
                result.append("\\u" + String(repeating: "0", count: 4 - hex.count) + hex)
            default:
                result.unicodeScalars.append(scalar)
            }
        }
        result.append("\"")
    }

    mutating func writeArray<T>(_ items: [T], writeItem: (T, inout BridgeJSONWriter) -> Void) {
        result.append("[")
        for (i, item) in items.enumerated() {
            if i > 0 { result.append(",") }
            writeItem(item, &self)
        }
        result.append("]")
    }

    /// 키 순서를 고정하려고 키를 정렬해 쓴다.
    mutating func writeObject<T>(_ items: [String: T], writeItem: (T, inout BridgeJSONWriter) -> Void) {
        result.append("{")
        for (i, key) in items.keys.sorted().enumerated() {
            self.key(key, isFirst: i == 0)
            writeItem(items[key]!, &self)
        }
        result.append("}")
    }
}

private enum BridgeJSONValue: Equatable {
    case null
    case bool(Bool)
    case number(String)
    case string(String)
    case array([BridgeJSONValue])
    case object([String: BridgeJSONValue])

    func asBool() throws -> Bool {
        guard case .bool(let v) = self else { throw BridgeJSONError.expectedBool("Bool") }
        return v
    }

    func asInt() throws -> Int {
        guard case .number(let raw) = self, let v = Int(raw) else { throw BridgeJSONError.expectedNumber("Int") }
        return v
    }

    func asInt64() throws -> Int64 {
        guard case .number(let raw) = self, let v = Int64(raw) else { throw BridgeJSONError.expectedNumber("Int64") }
        return v
    }

    func asDouble() throws -> Double {
        guard case .number(let raw) = self, let v = Double(raw) else { throw BridgeJSONError.expectedNumber("Double") }
        return v
    }

    func asString() throws -> String {
        guard case .string(let v) = self else { throw BridgeJSONError.expectedString("String") }
        return v
    }

    func asArray() throws -> [BridgeJSONValue] {
        guard case .array(let v) = self else { throw BridgeJSONError.expectedArray("Array") }
        return v
    }

    func asObject() throws -> [String: BridgeJSONValue] {
        guard case .object(let v) = self else { throw BridgeJSONError.expectedObject("Dictionary") }
        return v
    }

    /// 범위를 벗어나거나 정수가 아니면 실패한다(손실 변환 금지).
    func asInteger<T: FixedWidthInteger>(_ type: T.Type) throws -> T {
        guard case .number(let raw) = self, let v = T(raw) else { throw BridgeJSONError.expectedNumber(String(describing: T.self)) }
        return v
    }
}

private struct BridgeJSONParser {
    private let bytes: [UInt8]
    private var idx: Int = 0

    static func parse(_ text: String) throws -> BridgeJSONValue {
        var parser = BridgeJSONParser(bytes: Array(text.utf8))
        let val = try parser.parseValue()
        parser.skipWhitespace()
        guard parser.idx == parser.bytes.count else { throw BridgeJSONError.invalidJSON }
        return val
    }

    private mutating func skipWhitespace() {
        while idx < bytes.count {
            switch bytes[idx] {
            case 0x20, 0x09, 0x0A, 0x0D: idx += 1
            default: return
            }
        }
    }

    private mutating func parseValue() throws -> BridgeJSONValue {
        skipWhitespace()
        guard idx < bytes.count else { throw BridgeJSONError.invalidJSON }
        switch bytes[idx] {
        case 0x7B: return try parseObject()
        case 0x5B: return try parseArray()
        case 0x22: return .string(try parseString())
        case 0x74:
            guard matchLiteral("true") else { throw BridgeJSONError.invalidJSON }
            return .bool(true)
        case 0x66:
            guard matchLiteral("false") else { throw BridgeJSONError.invalidJSON }
            return .bool(false)
        case 0x6E:
            guard matchLiteral("null") else { throw BridgeJSONError.invalidJSON }
            return .null
        default:
            return try parseNumber()
        }
    }

    private mutating func matchLiteral(_ lit: String) -> Bool {
        let utf8 = Array(lit.utf8)
        guard idx + utf8.count <= bytes.count else { return false }
        for i in 0..<utf8.count where bytes[idx + i] != utf8[i] { return false }
        idx += utf8.count
        return true
    }

    private mutating func parseObject() throws -> BridgeJSONValue {
        idx += 1
        var map: [String: BridgeJSONValue] = [:]
        skipWhitespace()
        if idx < bytes.count, bytes[idx] == 0x7D { idx += 1; return .object(map) }
        while true {
            skipWhitespace()
            let key = try parseString()
            skipWhitespace()
            guard idx < bytes.count, bytes[idx] == 0x3A else { throw BridgeJSONError.invalidJSON }
            idx += 1
            map[key] = try parseValue()
            skipWhitespace()
            guard idx < bytes.count else { throw BridgeJSONError.invalidJSON }
            if bytes[idx] == 0x7D { idx += 1; return .object(map) }
            guard bytes[idx] == 0x2C else { throw BridgeJSONError.invalidJSON }
            idx += 1
        }
    }

    private mutating func parseArray() throws -> BridgeJSONValue {
        idx += 1
        var items: [BridgeJSONValue] = []
        skipWhitespace()
        if idx < bytes.count, bytes[idx] == 0x5D { idx += 1; return .array(items) }
        while true {
            items.append(try parseValue())
            skipWhitespace()
            guard idx < bytes.count else { throw BridgeJSONError.invalidJSON }
            if bytes[idx] == 0x5D { idx += 1; return .array(items) }
            guard bytes[idx] == 0x2C else { throw BridgeJSONError.invalidJSON }
            idx += 1
        }
    }

    private mutating func parseString() throws -> String {
        guard idx < bytes.count, bytes[idx] == 0x22 else { throw BridgeJSONError.invalidJSON }
        idx += 1
        var out: [UInt8] = []
        while idx < bytes.count {
            let b = bytes[idx]
            idx += 1
            if b == 0x22 {
                guard let s = String(bytes: out, encoding: .utf8) else { throw BridgeJSONError.invalidJSON }
                return s
            }
            if b == 0x5C {
                guard idx < bytes.count else { throw BridgeJSONError.invalidJSON }
                let esc = bytes[idx]
                idx += 1
                switch esc {
                case 0x22: out.append(0x22)
                case 0x5C: out.append(0x5C)
                case 0x2F: out.append(0x2F)
                case 0x62: out.append(0x08)
                case 0x66: out.append(0x0C)
                case 0x6E: out.append(0x0A)
                case 0x72: out.append(0x0D)
                case 0x74: out.append(0x09)
                case 0x75:
                    guard idx + 4 <= bytes.count,
                          let hex = String(bytes: bytes[idx..<(idx + 4)], encoding: .utf8),
                          let code = UInt32(hex, radix: 16),
                          let scalar = UnicodeScalar(code) else {
                        throw BridgeJSONError.invalidJSON
                    }
                    idx += 4
                    out.append(contentsOf: String(scalar).utf8)
                default: throw BridgeJSONError.invalidJSON
                }
            } else {
                out.append(b)
            }
        }
        throw BridgeJSONError.invalidJSON
    }

    private mutating func parseNumber() throws -> BridgeJSONValue {
        let start = idx
        while idx < bytes.count {
            let b = bytes[idx]
            let isNum = (b >= 0x30 && b <= 0x39) || b == 0x2D || b == 0x2B || b == 0x2E || b == 0x65 || b == 0x45
            if !isNum { break }
            idx += 1
        }
        guard idx > start, let raw = String(bytes: bytes[start..<idx], encoding: .utf8) else {
            throw BridgeJSONError.invalidJSON
        }
        return .number(raw)
    }
}
"""#

/// Foundation 타입(`Date`·`URL`·`UUID`·`Data`)을 쓸 때만 넣는다. Wasm·Android는 FoundationEssentials를 쓴다.
let foundationImport = """
#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif
"""

/// `foundationImport`가 대신 가져오므로 따로 import하지 않는 모듈.
let foundationModules: Set<String> = ["Foundation", "FoundationEssentials"]

let runtimeFoundationHelpers = #"""
extension BridgeJSONWriter {
    /// epoch 밀리초 정수로 쓴다.
    mutating func writeDate(_ v: Date) {
        writeInt64(Int64((v.timeIntervalSince1970 * 1000).rounded()))
    }
}

extension BridgeJSONValue {
    func asDate() throws -> Date {
        Date(timeIntervalSince1970: try asDouble() / 1000)
    }

    func asURL() throws -> URL {
        let raw = try asString()
        guard let v = URL(string: raw) else { throw BridgeJSONError.invalidValue("URL: \(raw)") }
        return v
    }

    func asUUID() throws -> UUID {
        let raw = try asString()
        guard let v = UUID(uuidString: raw) else { throw BridgeJSONError.invalidValue("UUID: \(raw)") }
        return v
    }

    func asData() throws -> Data {
        let raw = try asString()
        guard let v = Data(base64Encoded: raw) else { throw BridgeJSONError.invalidValue("Data(Base64)") }
        return v
    }
}
"""#
