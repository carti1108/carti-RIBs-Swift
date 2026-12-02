/// Swift 타입 하나를 생성 코덱의 인코딩·디코딩 식으로 바꾸는 규칙(wire v1, `docs/wire-format.md`).
extension SwiftChannelGenerator {
    /// Swift 값 식 `expr`을 `JSONValue` 식으로 바꾼다.
    static func swiftEncodeExpr(_ expr: String, type: BridgeType, schema: BridgeSchema) -> String {
        switch type {
        case .primitive(.bool): return ".bool(\(expr))"
        case .primitive(.int): return "bridgeInt32(\(expr))"
        case .primitive(.int8), .primitive(.int16), .primitive(.int32),
             .primitive(.uint8), .primitive(.uint16), .primitive(.uint32):
            return ".number(String(\(expr)))"
        case .primitive(.int64), .primitive(.uint64): return ".string(String(\(expr)))"
        case .primitive(.float): return "bridgeNumber(Double(\(expr)))"
        case .primitive(.double): return "bridgeNumber(\(expr))"
        case .primitive(.string): return ".string(\(expr))"
        case .primitive(.decimal): return ".string(\(expr).description)"
        case .primitive(.date): return "bridgeDate(\(expr))"
        case .primitive(.url): return ".string(\(expr).absoluteString)"
        case .primitive(.uuid): return ".string(\(expr).uuidString)"
        case .primitive(.data): return ".string(\(expr).base64EncodedString())"
        case .optional(let inner):
            return "(\(expr)).map { item in \(swiftEncodeExpr("item", type: inner, schema: schema)) } ?? .null"
        case .array(let inner):
            return ".array(\(expr).map { item in \(swiftEncodeExpr("item", type: inner, schema: schema)) })"
        case .set(let inner):
            return ".array(\(sortedSetExpr(expr, element: inner, schema: schema)).map { item in \(swiftEncodeExpr("item", type: inner, schema: schema)) })"
        case .dictionary(let key, let value):
            let encodeValue = swiftEncodeExpr("item", type: value, schema: schema)
            switch schema.dictionaryShape(key: key) {
            case .object:
                return ".object(\(expr).mapValues { item in \(encodeValue) })"
            case .stringEnumObject:
                let encodeEntryValue = swiftEncodeExpr("entry.value", type: value, schema: schema)
                return ".object(Dictionary(uniqueKeysWithValues: \(expr).map { entry in (entry.key.rawValue, \(encodeEntryValue)) }))"
            case .entries:
                let encodeKey = swiftEncodeExpr("item", type: key, schema: schema)
                return "bridgeEncodeEntries(\(sortedEntriesExpr(expr, key: key, schema: schema)), key: { item in \(encodeKey) }, value: { item in \(encodeValue) })"
            }
        case .named(let fullName):
            return "encode\(swiftFuncSuffix(for: fullName))(\(expr))"
        case .mapped(let name):
            guard let mapping = schema.typeMappings[name] else { preconditionFailure("missing type mapping for \(name)") }
            let wire = mapping.swiftEncode.applyingTemplate(to: expr)
            switch mapping.wire {
            case .string: return ".string(\(wire))"
            case .number: return "bridgeNumber(\(wire))"
            case .bool: return ".bool(\(wire))"
            }
        }
    }

    /// 같은 상태가 늘 같은 JSON이 되도록 정렬할 수 있는 원소(숫자, 문자열, 날짜, URL·UUID, raw 값 enum)를 정렬한다.
    static func sortedSetExpr(_ expr: String, element: BridgeType, schema: BridgeSchema) -> String {
        guard let key = sortKey(element, schema: schema) else { return "Array(\(expr))" }
        return key.isEmpty ? "\(expr).sorted()" : "\(expr).sorted { $0\(key) < $1\(key) }"
    }

    static func sortedEntriesExpr(_ expr: String, key: BridgeType, schema: BridgeSchema) -> String {
        guard let sortKey = sortKey(key, schema: schema) else { return "\(expr).map { $0 }" }
        return "\(expr).sorted { $0.key\(sortKey) < $1.key\(sortKey) }"
    }

    /// 정렬에 쓸 접미 식. 빈 문자열이면 값 자체를 비교하고, nil이면 정렬하지 않는다.
    private static func sortKey(_ type: BridgeType, schema: BridgeSchema) -> String? {
        switch type {
        case .primitive(.bool), .primitive(.data): return nil
        case .primitive(.url): return ".absoluteString"
        case .primitive(.uuid): return ".uuidString"
        case .primitive: return ""
        case .named(let fullName):
            if case .enum(let e) = schema.namedTypes[fullName], e.rawType != nil { return ".rawValue" }
            return nil
        case .optional, .array, .set, .dictionary, .mapped:
            return nil
        }
    }

    /// 구조체 필드·enum 연관값 하나를 `map`에서 읽는 식. Optional은 키가 없어도 된다.
    static func swiftDecodeField(key: String, type: BridgeType, schema: BridgeSchema) -> String {
        if case .optional = type {
            return swiftDecodeValue("(map[\"\(key)\"] ?? .null)", type: type, schema: schema)
        }
        return swiftDecodeValue("(try bridgeField(map, \"\(key)\"))", type: type, schema: schema)
    }

    /// `JSONValue` 식 `value`를 Swift 값으로 바꾸는 식. 식 앞에 `try`가 붙는다.
    static func swiftDecodeValue(_ value: String, type: BridgeType, schema: BridgeSchema) -> String {
        switch type {
        case .primitive(.bool): return "try \(value).bridgeBool()"
        case .primitive(.int):
            // Swift `Int`는 wire에서 `int32`다(ADR-0040).
            return "Int(try \(value).bridgeInteger(Int32.self))"
        case .primitive(.int8), .primitive(.int16), .primitive(.int32),
             .primitive(.uint8), .primitive(.uint16), .primitive(.uint32):
            return "try \(value).bridgeInteger(\(swiftTypeName(type)).self)"
        case .primitive(.int64), .primitive(.uint64):
            return "try \(value).bridgeIntegerString(\(swiftTypeName(type)).self)"
        case .primitive(.float): return "Float(try \(value).bridgeDouble())"
        case .primitive(.double): return "try \(value).bridgeDouble()"
        case .primitive(.string): return "try \(value).bridgeString()"
        case .primitive(.decimal): return "try \(value).bridgeDecimal()"
        case .primitive(.date): return "try \(value).bridgeDate()"
        case .primitive(.url): return "try \(value).bridgeURL()"
        case .primitive(.uuid): return "try \(value).bridgeUUID()"
        case .primitive(.data): return "try \(value).bridgeData()"
        case .optional(let inner):
            return "try \(value).bridgeNonNull.map { item in \(swiftDecodeValue("item", type: inner, schema: schema)) }"
        case .array(let inner):
            return "try \(value).bridgeArray().map { item in \(swiftDecodeValue("item", type: inner, schema: schema)) }"
        case .set(let inner):
            return "Set(try \(value).bridgeArray().map { item in \(swiftDecodeValue("item", type: inner, schema: schema)) })"
        case .dictionary(let key, let valueType):
            let decodeValue = swiftDecodeValue("item", type: valueType, schema: schema)
            switch schema.dictionaryShape(key: key) {
            case .object:
                return "try bridgeKeyedObject(\(value), key: { $0 }, value: { item in \(decodeValue) })"
            case .stringEnumObject:
                let decodeKey = swiftDecodeValue("JSONValue.string(item)", type: key, schema: schema)
                return "try bridgeKeyedObject(\(value), key: { item in \(decodeKey) }, value: { item in \(decodeValue) })"
            case .entries:
                let decodeKey = swiftDecodeValue("item", type: key, schema: schema)
                return "try bridgeEntries(\(value), key: { item in \(decodeKey) }, value: { item in \(decodeValue) })"
            }
        case .named(let fullName):
            return "try decode\(swiftFuncSuffix(for: fullName))(\(value))"
        case .mapped(let name):
            guard let mapping = schema.typeMappings[name] else { preconditionFailure("missing type mapping for \(name)") }
            let wire: String
            switch mapping.wire {
            case .string: wire = "try \(value).bridgeString()"
            case .number: wire = "try \(value).bridgeDouble()"
            case .bool: wire = "try \(value).bridgeBool()"
            }
            return "try bridgeMapped(\(mapping.swiftDecode.applyingTemplate(to: wire)), \"\(name)\")"
        }
    }

    /// Swift 소스 표기. 제네릭 타입은 `genericArguments`가 돌려준 타입 인자를 붙인다(`Page<Tag>`).
    static func swiftTypeName(_ type: BridgeType, genericArguments: (String) -> [BridgeType] = { _ in [] }) -> String {
        func name(_ inner: BridgeType) -> String { swiftTypeName(inner, genericArguments: genericArguments) }
        switch type {
        case .primitive(let p): return p.rawValue
        case .optional(let inner): return "\(name(inner))?"
        case .array(let inner): return "[\(name(inner))]"
        case .set(let inner): return "Set<\(name(inner))>"
        case .dictionary(let key, let value): return "[\(name(key)): \(name(value))]"
        case .mapped(let fullName): return fullName
        case .named(let fullName):
            let arguments = genericArguments(fullName)
            return arguments.isEmpty ? fullName : "\(fullName)<\(arguments.map(name).joined(separator: ", "))>"
        }
    }

    static func swiftTypeName(_ type: BridgeType, schema: BridgeSchema) -> String {
        swiftTypeName(type) { schema.namedTypes[$0]?.genericArguments ?? [] }
    }

    static func swiftFuncSuffix(for fullName: String) -> String {
        fullName.split(separator: ".").map(String.init).joined()
    }
}
