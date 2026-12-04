/// Swift 타입 하나를 Kotlin 타입과 `org.json` 변환 식으로 바꾸는 규칙(wire v1, `docs/wire-format.md`).
extension KotlinGenerator {
    /// JSON 값(`Any?`) 식 `expr`을 Kotlin 값으로 바꾸는 식. 중첩 람다 변수는 `depth`로 이름을 나눈다.
    static func decodeExpr(_ expr: String, type: BridgeType, schema: BridgeSchema, depth: Int, scope: KotlinNameScope = .topLevel) -> String {
        let next = depth + 1
        switch type {
        case .primitive(let p):
            return decodePrimitive(expr, p)
        case .optional(let inner):
            let v = "v\(depth)"
            return "\(expr).let { \(v) -> if (bridgeIsNull(\(v))) null else \(decodeExpr(v, type: inner, schema: schema, depth: next, scope: scope)) }"
        case .array(let inner), .set(let inner):
            let a = "a\(depth)", i = "i\(depth)"
            let element = decodeExpr("\(a).get(\(i))", type: inner, schema: schema, depth: next, scope: scope)
            let list = "(\(expr) as JSONArray).let { \(a) -> List(\(a).length()) { \(i) -> \(element) } }"
            if case .set = type { return "\(list).toSet()" }
            return list
        case .dictionary(let key, let value):
            let o = "o\(depth)", k = "k\(depth)"
            let decodeValue = decodeExpr("\(o).get(\(k))", type: value, schema: schema, depth: next, scope: scope)
            switch schema.dictionaryShape(key: key) {
            case .object:
                return "(\(expr) as JSONObject).let { \(o) -> \(o).keys().asSequence().associateWith { \(k) -> \(decodeValue) } }"
            case .stringEnumObject:
                let decodeKey = decodeExpr(k, type: key, schema: schema, depth: next, scope: scope)
                return "(\(expr) as JSONObject).let { \(o) -> bridgeUniqueMap(\(o).keys().asSequence().map { \(k) -> \(decodeKey) to \(decodeValue) }.toList()) }"
            case .entries:
                let a = "a\(depth)", i = "i\(depth)", e = "e\(depth)"
                let decodeKey = decodeExpr("\(e).get(\"key\")", type: key, schema: schema, depth: next, scope: scope)
                let decodeEntryValue = decodeExpr("\(e).get(\"value\")", type: value, schema: schema, depth: next, scope: scope)
                return "(\(expr) as JSONArray).let { \(a) -> bridgeUniqueMap(List(\(a).length()) { \(i) -> (\(a).get(\(i)) as JSONObject).let { \(e) -> \(decodeKey) to \(decodeEntryValue) } }) }"
            }
        case .named(let fullName):
            let ktName = scope.name(ktTypeName(for: fullName))
            if case .enum(let e) = schema.namedTypes[fullName], e.isSimple {
                let raw = e.rawType == .int
                    ? "bridgeInteger(\(expr), Int.MIN_VALUE.toLong(), Int.MAX_VALUE.toLong()).toInt()"
                    : "(\(expr) as String)"
                return "\(ktName).fromJsonValue(\(raw))"
            }
            return "\(ktName).fromJson(\(expr) as JSONObject)"
        case .mapped(let name):
            let mapping = schema.typeMappings[name]!
            let wire: String
            switch mapping.wire {
            case .string: wire = "(\(expr) as String)"
            case .number: wire = "(\(expr) as Number).toDouble()"
            case .bool: wire = "(\(expr) as Boolean)"
            }
            return mapping.kotlinDecode?.applyingTemplate(to: wire) ?? wire
        }
    }

    /// 정수는 범위를 확인한다. org.json은 소수·큰 수를 `Double`·`BigDecimal`로 읽으므로 그대로 자르면 값을 잃는다.
    static func decodePrimitive(_ expr: String, _ p: BridgePrimitive) -> String {
        switch p {
        case .bool: "(\(expr) as Boolean)"
        case .int, .int32: "bridgeInteger(\(expr), Int.MIN_VALUE.toLong(), Int.MAX_VALUE.toLong()).toInt()"
        case .int8: "bridgeInteger(\(expr), Byte.MIN_VALUE.toLong(), Byte.MAX_VALUE.toLong()).toByte()"
        case .int16: "bridgeInteger(\(expr), Short.MIN_VALUE.toLong(), Short.MAX_VALUE.toLong()).toShort()"
        case .date: "bridgeInteger(\(expr), Long.MIN_VALUE, Long.MAX_VALUE)"
        case .uint8: "bridgeInteger(\(expr), 0, UByte.MAX_VALUE.toLong()).toUByte()"
        case .uint16: "bridgeInteger(\(expr), 0, UShort.MAX_VALUE.toLong()).toUShort()"
        case .uint32: "bridgeInteger(\(expr), 0, UInt.MAX_VALUE.toLong()).toUInt()"
        case .int64: "(\(expr) as String).toLong()"
        case .uint64: "(\(expr) as String).toULong()"
        case .decimal: "java.math.BigDecimal(\(expr) as String)"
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
        case .primitive(.int64), .primitive(.uint64):
            return "\(expr).toString()"
        case .primitive(.decimal):
            return "\(expr).toPlainString()"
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
        case .dictionary(let key, let value):
            let k = "k\(depth)", x = "x\(depth)"
            let encodeValue = encodeExpr(x, type: value, schema: schema, depth: next)
            switch schema.dictionaryShape(key: key) {
            case .object:
                return "JSONObject().apply { \(expr).forEach { (\(k), \(x)) -> put(\(k), \(encodeValue)) } }"
            case .stringEnumObject:
                return "JSONObject().apply { \(expr).forEach { (\(k), \(x)) -> put(\(k).rawValue, \(encodeValue)) } }"
            case .entries:
                let encodeKey = encodeExpr(k, type: key, schema: schema, depth: next)
                return "JSONArray().apply { \(expr).forEach { (\(k), \(x)) -> put(JSONObject().put(\"key\", \(encodeKey)).put(\"value\", \(encodeValue))) } }"
            }
        case .named(let fullName):
            if case .enum(let e) = schema.namedTypes[fullName], e.isSimple {
                return "\(expr).rawValue"
            }
            return "\(expr).toJson()"
        case .mapped(let name):
            return schema.typeMappings[name]!.kotlinEncode?.applyingTemplate(to: expr) ?? expr
        }
    }

    static func ktType(_ type: BridgeType, schema: BridgeSchema, scope: KotlinNameScope = .topLevel) -> String {
        switch type {
        case .primitive(let p): ktPrimitive(p)
        case .optional(let inner): "\(ktType(inner, schema: schema, scope: scope))?"
        case .array(let inner): "List<\(ktType(inner, schema: schema, scope: scope))>"
        case .set(let inner): "Set<\(ktType(inner, schema: schema, scope: scope))>"
        case .dictionary(let key, let value): "Map<\(ktType(key, schema: schema, scope: scope)), \(ktType(value, schema: schema, scope: scope))>"
        case .named(let fullName): scope.name(ktTypeName(for: fullName))
        case .mapped(let name): mappedKotlinType(schema.typeMappings[name]!)
        }
    }

    private static func mappedKotlinType(_ mapping: TypeMapping) -> String {
        if let type = mapping.kotlinType { return type }
        switch mapping.wire {
        case .string: return "String"
        case .number: return "Double"
        case .bool: return "Boolean"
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
        case .uint64: "ULong"
        case .float: "Float"
        case .double: "Double"
        case .string: "String"
        case .decimal: "java.math.BigDecimal"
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

/// 계약 타입 이름을 쓰는 자리. sealed interface 안에서는 같은 이름의 case 클래스가 바깥 타입을 가리므로
/// 겹치는 이름만 패키지 이름을 붙여 가리킨다.
struct KotlinNameScope {
    static let topLevel = KotlinNameScope(packageName: "", shadowed: [])

    let packageName: String
    let shadowed: Set<String>

    func name(_ typeName: String) -> String {
        shadowed.contains(typeName) ? "\(packageName).\(typeName)" : typeName
    }
}
