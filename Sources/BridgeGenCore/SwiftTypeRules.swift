/// Swift 타입 하나를 생성 코덱의 인코딩·디코딩 식으로 바꾸는 규칙. wire 규칙(#43)을 바꿀 때 고치는 곳이다.
extension SwiftChannelGenerator {
    static func swiftEncodeExpr(_ expr: String, type: BridgeType, schema: BridgeSchema, writer: String = "writer") -> String {
        switch type {
        case .primitive(.bool): return "\(writer).writeBool(\(expr))"
        case .primitive(.int): return "\(writer).writeInt(\(expr))"
        case .primitive(.int64): return "\(writer).writeInt64(\(expr))"
        case .primitive(.int8), .primitive(.int16), .primitive(.int32),
             .primitive(.uint8), .primitive(.uint16), .primitive(.uint32):
            return "\(writer).writeInteger(\(expr))"
        case .primitive(.float): return "\(writer).writeDouble(Double(\(expr)))"
        case .primitive(.double): return "\(writer).writeDouble(\(expr))"
        case .primitive(.string): return "\(writer).writeString(\(expr))"
        case .primitive(.date): return "\(writer).writeDate(\(expr))"
        case .primitive(.url): return "\(writer).writeString(\(expr).absoluteString)"
        case .primitive(.uuid): return "\(writer).writeString(\(expr).uuidString)"
        case .primitive(.data): return "\(writer).writeString(\(expr).base64EncodedString())"
        case .optional(let inner):
            return "if let v = \(expr) { \(swiftEncodeExpr("v", type: inner, schema: schema, writer: writer)) } else { \(writer).writeNull() }"
        case .array(let inner):
            return "\(writer).writeArray(\(expr)) { item, w in \(swiftEncodeExpr("item", type: inner, schema: schema, writer: "w")) }"
        case .set(let inner):
            return "\(writer).writeArray(\(sortedSetExpr(expr, element: inner, schema: schema))) { item, w in \(swiftEncodeExpr("item", type: inner, schema: schema, writer: "w")) }"
        case .dictionary(let inner):
            return "\(writer).writeObject(\(expr)) { item, w in \(swiftEncodeExpr("item", type: inner, schema: schema, writer: "w")) }"
        case .named(let fullName):
            return "encode\(swiftFuncSuffix(for: fullName))(\(expr), into: &\(writer))"
        }
    }

    /// 같은 상태가 늘 같은 JSON이 되도록 `Set`을 정렬해 배열로 바꾸는 식.
    /// 순서를 정할 수 있는 원소(숫자, 문자열, 날짜, URL·UUID, raw 값 enum)만 정렬하고, 나머지는 `Set` 순서대로 둔다.
    static func sortedSetExpr(_ expr: String, element: BridgeType, schema: BridgeSchema) -> String {
        switch element {
        case .primitive(.bool), .primitive(.data):
            return "Array(\(expr))"
        case .primitive(.url):
            return "\(expr).sorted { $0.absoluteString < $1.absoluteString }"
        case .primitive(.uuid):
            return "\(expr).sorted { $0.uuidString < $1.uuidString }"
        case .primitive:
            return "\(expr).sorted()"
        case .named(let fullName):
            if case .enum(let e) = schema.namedTypes[fullName], e.rawType != nil {
                return "\(expr).sorted { $0.rawValue < $1.rawValue }"
            }
            return "Array(\(expr))"
        case .optional, .array, .set, .dictionary:
            return "Array(\(expr))"
        }
    }

    static func swiftDecodeField(key: String, type: BridgeType, schema: BridgeSchema) -> String {
        switch type {
        case .optional(let inner):
            let innerDecode = swiftDecodeValue("raw", type: inner, schema: schema)
            return "try { () -> \(swiftTypeName(type)) in guard let raw = map[\"\(key)\"], raw != .null else { return nil }; return \(innerDecode) }()"
        default:
            let innerDecode = swiftDecodeValue("raw", type: type, schema: schema)
            return "try { () -> \(swiftTypeName(type)) in guard let raw = map[\"\(key)\"] else { throw BridgeJSONError.missingField(\"\(key)\") }; return \(innerDecode) }()"
        }
    }

    static func swiftDecodeValue(_ varName: String, type: BridgeType, schema: BridgeSchema) -> String {
        switch type {
        case .primitive(.bool): return "try \(varName).asBool()"
        case .primitive(.int): return "try \(varName).asInt()"
        case .primitive(.int64): return "try \(varName).asInt64()"
        case .primitive(.int8), .primitive(.int16), .primitive(.int32),
             .primitive(.uint8), .primitive(.uint16), .primitive(.uint32):
            return "try \(varName).asInteger(\(swiftTypeName(type)).self)"
        case .primitive(.float): return "Float(try \(varName).asDouble())"
        case .primitive(.double): return "try \(varName).asDouble()"
        case .primitive(.string): return "try \(varName).asString()"
        case .primitive(.date): return "try \(varName).asDate()"
        case .primitive(.url): return "try \(varName).asURL()"
        case .primitive(.uuid): return "try \(varName).asUUID()"
        case .primitive(.data): return "try \(varName).asData()"
        case .optional(let inner):
            return "\(varName) == .null ? nil : \(swiftDecodeValue(varName, type: inner, schema: schema))"
        case .array(let inner):
            return "try \(varName).asArray().map { item in \(swiftDecodeValue("item", type: inner, schema: schema)) }"
        case .set(let inner):
            return "Set(try \(varName).asArray().map { item in \(swiftDecodeValue("item", type: inner, schema: schema)) })"
        case .dictionary(let inner):
            return "try \(varName).asObject().mapValues { item in \(swiftDecodeValue("item", type: inner, schema: schema)) }"
        case .named(let fullName):
            return "try decode\(swiftFuncSuffix(for: fullName))(from: \(varName))"
        }
    }

    static func swiftTypeName(_ type: BridgeType) -> String {
        switch type {
        case .primitive(let p): return p.rawValue
        case .optional(let inner): return "\(swiftTypeName(inner))?"
        case .array(let inner): return "[\(swiftTypeName(inner))]"
        case .set(let inner): return "Set<\(swiftTypeName(inner))>"
        case .dictionary(let inner): return "[String: \(swiftTypeName(inner))]"
        case .named(let fullName): return fullName
        }
    }

    static func swiftFuncSuffix(for fullName: String) -> String {
        fullName.split(separator: ".").map(String.init).joined()
    }
}
