/// Swift 타입 하나를 Kotlin 타입과 `org.json` 변환 식으로 바꾸는 규칙. wire 규칙(#43)을 바꿀 때 고치는 곳이다.
extension KotlinGenerator {
    static func decodeExpr(_ expr: String, type: BridgeType, schema: BridgeSchema, depth: Int) -> String {
        let next = depth + 1
        switch type {
        case .primitive(let p):
            return decodePrimitive(expr, p)
        case .optional(let inner):
            let v = "v\(depth)"
            return "\(expr).let { \(v) -> if (bridgeIsNull(\(v))) null else \(decodeExpr(v, type: inner, schema: schema, depth: next)) }"
        case .array(let inner), .set(let inner):
            let a = "a\(depth)", i = "i\(depth)"
            let element = decodeExpr("\(a).get(\(i))", type: inner, schema: schema, depth: next)
            let list = "(\(expr) as JSONArray).let { \(a) -> List(\(a).length()) { \(i) -> \(element) } }"
            if case .set = type { return "\(list).toSet()" }
            return list
        case .dictionary(let inner):
            let o = "o\(depth)", k = "k\(depth)"
            let value = decodeExpr("\(o).get(\(k))", type: inner, schema: schema, depth: next)
            return "(\(expr) as JSONObject).let { \(o) -> \(o).keys().asSequence().associateWith { \(k) -> \(value) } }"
        case .named(let fullName):
            let ktName = ktTypeName(for: fullName)
            if case .enum(let e) = schema.namedTypes[fullName], e.isSimple {
                let raw = e.rawType == .int ? "(\(expr) as Number).toInt()" : "(\(expr) as String)"
                return "\(ktName).fromJsonValue(\(raw))"
            }
            return "\(ktName).fromJson(\(expr) as JSONObject)"
        }
    }

    static func decodePrimitive(_ expr: String, _ p: BridgePrimitive) -> String {
        switch p {
        case .bool: "(\(expr) as Boolean)"
        case .int, .int32: "(\(expr) as Number).toInt()"
        case .int8: "(\(expr) as Number).toByte()"
        case .int16: "(\(expr) as Number).toShort()"
        case .int64, .date: "(\(expr) as Number).toLong()"
        case .uint8: "(\(expr) as Number).toInt().toUByte()"
        case .uint16: "(\(expr) as Number).toInt().toUShort()"
        case .uint32: "(\(expr) as Number).toLong().toUInt()"
        case .float: "(\(expr) as Number).toFloat()"
        case .double: "(\(expr) as Number).toDouble()"
        case .string, .url, .uuid, .data: "(\(expr) as String)"
        }
    }

    /// Kotlin 값 식 `expr`을 `JSONObject.put`·`JSONArray.put`에 넣을 값으로 바꾸는 식.
    static func encodeExpr(_ expr: String, type: BridgeType, schema: BridgeSchema, depth: Int) -> String {
        let next = depth + 1
        switch type {
        case .primitive(.uint8), .primitive(.uint16):
            return "\(expr).toInt()"
        case .primitive(.uint32):
            return "\(expr).toLong()"
        case .primitive:
            return expr
        case .optional(let inner):
            let v = "v\(depth)"
            let converted = encodeExpr(v, type: inner, schema: schema, depth: next)
            if converted == v { return "\(expr) ?: JSONObject.NULL" }
            return "\(expr)?.let { \(v) -> \(converted) } ?: JSONObject.NULL"
        case .array(let inner), .set(let inner):
            let x = "x\(depth)"
            return "JSONArray().apply { \(expr).forEach { \(x) -> put(\(encodeExpr(x, type: inner, schema: schema, depth: next))) } }"
        case .dictionary(let inner):
            let k = "k\(depth)", x = "x\(depth)"
            return "JSONObject().apply { \(expr).forEach { (\(k), \(x)) -> put(\(k), \(encodeExpr(x, type: inner, schema: schema, depth: next))) } }"
        case .named(let fullName):
            if case .enum(let e) = schema.namedTypes[fullName], e.isSimple {
                return "\(expr).rawValue"
            }
            return "\(expr).toJson()"
        }
    }

    static func ktType(_ type: BridgeType) -> String {
        switch type {
        case .primitive(let p): ktPrimitive(p)
        case .optional(let inner): "\(ktType(inner))?"
        case .array(let inner): "List<\(ktType(inner))>"
        case .set(let inner): "Set<\(ktType(inner))>"
        case .dictionary(let inner): "Map<String, \(ktType(inner))>"
        case .named(let fullName): ktTypeName(for: fullName)
        }
    }

    static func ktPrimitive(_ p: BridgePrimitive) -> String {
        switch p {
        case .bool: "Boolean"
        case .int, .int32: "Int"
        case .int8: "Byte"
        case .int16: "Short"
        case .int64: "Long"
        case .uint8: "UByte"
        case .uint16: "UShort"
        case .uint32: "UInt"
        case .float: "Float"
        case .double: "Double"
        case .string: "String"
        // Date는 epoch 밀리초, URL·UUID·Data는 문자열(absoluteString, uuidString, Base64)이다.
        case .date: "Long"
        case .url, .uuid, .data: "String"
        }
    }

    static func ktTypeName(for fullName: String) -> String {
        fullName.split(separator: ".").map(String.init).joined()
    }

    static func pascalCase(_ name: String) -> String {
        guard let first = name.first else { return name }
        return first.uppercased() + name.dropFirst()
    }
}
