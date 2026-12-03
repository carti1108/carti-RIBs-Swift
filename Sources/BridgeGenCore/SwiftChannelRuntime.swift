// 생성 코덱에 그대로 넣는 런타임 코드. JSON 값은 `RIBsChannel.JSONValue`를 쓴다(ADR-0037, #43).
// 디코딩은 정보를 잃는 값(범위 밖 정수, 소수가 든 정수, 잘못된 Base64·UUID 등)을 오류로 던진다.

let runtimeJSONHelpers = #"""
enum BridgeJSONError: Error, Equatable {
    case typeMismatch(expected: String)
    case missingField(String)
    case unknownCase(String)
    case invalidValue(String)
    case duplicateKey(String)
}

extension JSONValue {
    fileprivate func bridgeBool() throws -> Bool {
        guard case .bool(let v) = self else { throw BridgeJSONError.typeMismatch(expected: "Bool") }
        return v
    }

    fileprivate func bridgeString() throws -> String {
        guard case .string(let v) = self else { throw BridgeJSONError.typeMismatch(expected: "String") }
        return v
    }

    /// JSON 정수. 소수·지수 표기나 범위 밖이면 실패한다.
    fileprivate func bridgeInteger<T: FixedWidthInteger>(_ type: T.Type) throws -> T {
        guard case .number(let raw) = self else { throw BridgeJSONError.typeMismatch(expected: "\(T.self)") }
        guard let v = T(raw) else { throw BridgeJSONError.invalidValue("\(T.self): \(raw)") }
        return v
    }

    /// 10진 문자열 정수(`Int64`·`UInt64`). 범위 밖이면 실패한다.
    fileprivate func bridgeIntegerString<T: FixedWidthInteger>(_ type: T.Type) throws -> T {
        guard case .string(let raw) = self else { throw BridgeJSONError.typeMismatch(expected: "\(T.self) string") }
        guard let v = T(raw) else { throw BridgeJSONError.invalidValue("\(T.self): \(raw)") }
        return v
    }

    fileprivate func bridgeDouble() throws -> Double {
        guard case .number(let raw) = self else { throw BridgeJSONError.typeMismatch(expected: "Double") }
        guard let v = Double(raw) else { throw BridgeJSONError.invalidValue("Double: \(raw)") }
        return v
    }

    fileprivate func bridgeArray() throws -> [JSONValue] {
        guard case .array(let v) = self else { throw BridgeJSONError.typeMismatch(expected: "Array") }
        return v
    }

    fileprivate func bridgeObject(_ typeName: String) throws -> [String: JSONValue] {
        guard case .object(let v) = self else { throw BridgeJSONError.typeMismatch(expected: typeName) }
        return v
    }

    /// `null`이면 nil.
    fileprivate var bridgeNonNull: JSONValue? {
        self == .null ? nil : self
    }
}

fileprivate func bridgeField(_ map: [String: JSONValue], _ key: String) throws -> JSONValue {
    guard let value = map[key] else { throw BridgeJSONError.missingField(key) }
    return value
}

/// Swift `Int`는 wire에서 `int32`다(ADR-0040). 범위 밖 값은 상태에 넣은 쪽의 계약 위반이다.
fileprivate func bridgeInt32(_ value: Int) -> JSONValue {
    precondition(Int32(exactly: value) != nil, "bridge-gen: Int \(value) is outside int32; use Int64")
    return .number(String(value))
}

/// NaN·무한대는 JSON에 쓸 수 없다. 상태에 넣은 쪽의 계약 위반이다.
fileprivate func bridgeNumber(_ value: Double) -> JSONValue {
    precondition(value.isFinite, "bridge-gen: \(value) cannot be encoded as JSON")
    return .number(String(value))
}

fileprivate func bridgeMapped<T>(_ value: T?, _ typeName: String) throws -> T {
    guard let value else { throw BridgeJSONError.invalidValue(typeName) }
    return value
}

/// 키가 문자열인 JSON 객체 → 딕셔너리.
fileprivate func bridgeKeyedObject<K: Hashable, V>(
    _ json: JSONValue,
    key: (String) throws -> K,
    value: (JSONValue) throws -> V
) throws -> [K: V] {
    var result: [K: V] = [:]
    for (rawKey, rawValue) in try json.bridgeObject("Dictionary") {
        let k = try key(rawKey)
        guard result[k] == nil else { throw BridgeJSONError.duplicateKey(rawKey) }
        result[k] = try value(rawValue)
    }
    return result
}

/// `[{"key": k, "value": v}]` → 딕셔너리. 같은 키가 두 번 나오면 실패한다.
fileprivate func bridgeEntries<K: Hashable, V>(
    _ json: JSONValue,
    key: (JSONValue) throws -> K,
    value: (JSONValue) throws -> V
) throws -> [K: V] {
    var result: [K: V] = [:]
    for entry in try json.bridgeArray() {
        let map = try entry.bridgeObject("Dictionary entry")
        let k = try key(try bridgeField(map, "key"))
        guard result[k] == nil else { throw BridgeJSONError.duplicateKey(String(describing: k)) }
        result[k] = try value(try bridgeField(map, "value"))
    }
    return result
}

fileprivate func bridgeEncodeEntries<K, V>(
    _ pairs: [(key: K, value: V)],
    key: (K) -> JSONValue,
    value: (V) -> JSONValue
) -> JSONValue {
    .array(pairs.map { .object(["key": key($0.key), "value": value($0.value)]) })
}
"""#

/// Foundation 타입(`Date`·`URL`·`UUID`·`Data`·`Decimal`)을 쓸 때만 넣는다. Wasm·Android는 FoundationEssentials를 쓴다.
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
/// epoch 밀리초 정수로 쓴다.
fileprivate func bridgeDate(_ v: Date) -> JSONValue {
    .number(String(Int64((v.timeIntervalSince1970 * 1000).rounded())))
}

extension JSONValue {
    fileprivate func bridgeDate() throws -> Date {
        Date(timeIntervalSince1970: try bridgeDouble() / 1000)
    }

    fileprivate func bridgeURL() throws -> URL {
        let raw = try bridgeString()
        guard let v = URL(string: raw) else { throw BridgeJSONError.invalidValue("URL: \(raw)") }
        return v
    }

    fileprivate func bridgeUUID() throws -> UUID {
        let raw = try bridgeString()
        guard let v = UUID(uuidString: raw) else { throw BridgeJSONError.invalidValue("UUID: \(raw)") }
        return v
    }

    fileprivate func bridgeData() throws -> Data {
        let raw = try bridgeString()
        guard let v = Data(base64Encoded: raw) else { throw BridgeJSONError.invalidValue("Data(Base64)") }
        return v
    }

    /// `-?[0-9]+(\.[0-9]+)?`만 받는다. `Decimal(string:)`은 앞부분만 읽고 나머지를 버리므로 먼저 문법을 확인한다.
    fileprivate func bridgeDecimal() throws -> Decimal {
        let raw = try bridgeString()
        guard Self.isDecimalLiteral(raw), let v = Decimal(string: raw) else {
            throw BridgeJSONError.invalidValue("Decimal: \(raw)")
        }
        return v
    }

    private static func isDecimalLiteral(_ raw: String) -> Bool {
        var digits = raw.utf8[...]
        if digits.first == UInt8(ascii: "-") { digits = digits.dropFirst() }
        let parts = digits.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
        guard (1...2).contains(parts.count) else { return false }
        return parts.allSatisfy { part in
            !part.isEmpty && part.allSatisfy { $0 >= UInt8(ascii: "0") && $0 <= UInt8(ascii: "9") }
        }
    }
}
"""#
