/// Swift 타입 하나를 Kotlin 타입과 `org.json` 변환 식으로 바꾸는 규칙(wire v1, `docs/wire-format.md`).
extension KotlinGenerator {
    /// JSON 값(`Any?`) 식 `expr`을 Kotlin 값으로 바꾸는 식. 중첩 람다 변수는 `depth`로 이름을 나눈다.
    static func decodeExpr(_ expr: String, type: BridgeType, schema: BridgeSchema, depth: Int, scope: KotlinNameScope = .topLevel) -> String {
        let next = depth + 1
        switch type {
        case .primitive(let p):
            return decodePrimitive(expr, p, scope: scope)
        case .optional(let inner):
            let v = "v\(depth)"
            return "\(expr).let { \(v) -> if (bridgeIsNull(\(v))) null else \(decodeExpr(v, type: inner, schema: schema, depth: next, scope: scope)) }"
        case .array(let inner), .set(let inner):
            let a = "a\(depth)", i = "i\(depth)"
            let element = decodeExpr("\(a).get(\(i))", type: inner, schema: schema, depth: next, scope: scope)
            let list = "(\(expr) as JSONArray).let { \(a) -> \(scope.name("List"))(\(a).length()) { \(i) -> \(element) } }"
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
                return "(\(expr) as JSONArray).let { \(a) -> bridgeUniqueMap(\(scope.name("List"))(\(a).length()) { \(i) -> (\(a).get(\(i)) as JSONObject).let { \(e) -> \(decodeKey) to \(decodeEntryValue) } }) }"
            }
        case .named(let fullName):
            let ktName = scope.name(ktTypeName(for: fullName))
            if case .enum(let e) = schema.namedTypes[fullName], e.isSimple {
                let raw = decodePrimitive(expr, e.rawType == .int ? .int : .string, scope: scope)
                return "\(ktName).fromJsonValue(\(raw))"
            }
            return "\(ktName).fromJson(\(expr) as JSONObject)"
        case .mapped(let name):
            let mapping = schema.typeMappings[name]!
            let wire: String
            switch mapping.wire {
            case .string: wire = decodePrimitive(expr, .string, scope: scope)
            case .number: wire = decodePrimitive(expr, .double, scope: scope)
            case .bool: wire = decodePrimitive(expr, .bool, scope: scope)
            }
            return mapping.kotlinDecode?.applyingTemplate(to: wire) ?? wire
        }
    }

    /// 정수는 범위를 확인한다. org.json은 소수·큰 수를 `Double`·`BigDecimal`로 읽으므로 그대로 자르면 값을 잃는다.
    static func decodePrimitive(_ expr: String, _ p: BridgePrimitive, scope: KotlinNameScope = .topLevel) -> String {
        let t = scope.name
        return switch p {
        case .bool: "(\(expr) as \(t("Boolean")))"
        case .int, .int32: "bridgeInteger(\(expr), \(t("Int")).MIN_VALUE.toLong(), \(t("Int")).MAX_VALUE.toLong()).toInt()"
        case .int8: "bridgeInteger(\(expr), \(t("Byte")).MIN_VALUE.toLong(), \(t("Byte")).MAX_VALUE.toLong()).toByte()"
        case .int16: "bridgeInteger(\(expr), \(t("Short")).MIN_VALUE.toLong(), \(t("Short")).MAX_VALUE.toLong()).toShort()"
        case .date: "bridgeInteger(\(expr), \(t("Long")).MIN_VALUE, \(t("Long")).MAX_VALUE)"
        case .uint8: "bridgeInteger(\(expr), 0, \(t("UByte")).MAX_VALUE.toLong()).toUByte()"
        case .uint16: "bridgeInteger(\(expr), 0, \(t("UShort")).MAX_VALUE.toLong()).toUShort()"
        case .uint32: "bridgeInteger(\(expr), 0, \(t("UInt")).MAX_VALUE.toLong()).toUInt()"
        case .int64: "(\(expr) as \(t("String"))).toLong()"
        case .uint64: "(\(expr) as \(t("String"))).toULong()"
        case .decimal: "java.math.BigDecimal(\(expr) as \(t("String")))"
        case .float: "(\(expr) as \(t("Number"))).toFloat()"
        case .double: "(\(expr) as \(t("Number"))).toDouble()"
        case .string, .url, .uuid, .data: "(\(expr) as \(t("String")))"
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
        case .primitive(let p): scope.name(ktPrimitive(p))
        case .optional(let inner): "\(ktType(inner, schema: schema, scope: scope))?"
        case .array(let inner): "\(scope.name("List"))<\(ktType(inner, schema: schema, scope: scope))>"
        case .set(let inner): "\(scope.name("Set"))<\(ktType(inner, schema: schema, scope: scope))>"
        case .dictionary(let key, let value): "\(scope.name("Map"))<\(ktType(key, schema: schema, scope: scope)), \(ktType(value, schema: schema, scope: scope))>"
        case .named(let fullName): scope.name(ktTypeName(for: fullName))
        case .mapped(let name): scope.name(mappedKotlinType(schema.typeMappings[name]!))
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

/// 생성물에 타입 이름을 쓰는 자리. sealed interface 안에서는 같은 이름의 case 클래스가 바깥 이름(계약 타입,
/// Kotlin 기본 타입)을 가리므로 겹치는 이름만 전체 이름으로 쓴다.
struct KotlinNameScope {
    static let topLevel = KotlinNameScope(qualified: [:])

    /// 생성물이 쓰는 Kotlin 기본 타입과 그 전체 이름.
    static let kotlinBuiltins: [String: String] = Dictionary(uniqueKeysWithValues:
        ["Boolean", "Byte", "Short", "Int", "Long", "UByte", "UShort", "UInt", "ULong", "Float", "Double", "Number", "String"]
            .map { ($0, "kotlin.\($0)") }
        + ["List", "Set", "Map"].map { ($0, "kotlin.collections.\($0)") }
    )

    let qualified: [String: String]

    /// `caseNames`가 가리는 이름만 전체 이름으로 바꾼다. 계약 타입은 `packageName`을 붙인다.
    init(caseNames: Set<String>, topLevelNames: Set<String>, packageName: String) {
        var qualified: [String: String] = [:]
        for name in caseNames {
            if topLevelNames.contains(name) {
                qualified[name] = "\(packageName).\(name)"
            } else if let builtin = Self.kotlinBuiltins[name] {
                qualified[name] = builtin
            }
        }
        self.qualified = qualified
    }

    private init(qualified: [String: String]) {
        self.qualified = qualified
    }

    func name(_ typeName: String) -> String {
        qualified[typeName] ?? typeName
    }
}
