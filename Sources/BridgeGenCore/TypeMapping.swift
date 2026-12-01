import RIBsChannel

/// 사용자 타입의 wire 기본형(`--type-map`).
public enum MappedWireType: String, Equatable, Sendable {
    case string
    case number
    case bool
}

/// Swift 타입 하나의 wire 형태와 언어별 변환(`--type-map`, #43).
///
/// 변환 식은 `$0`을 값 자리로 쓰는 템플릿이다.
/// - `swiftEncode`: Swift 값 → wire 값(`String`·`Double`·`Bool`)
/// - `swiftDecode`: wire 값 → Swift 값 또는 nil. nil이면 디코딩 오류다.
/// - `kotlinEncode`·`kotlinDecode`: Kotlin 값 ↔ wire 값. Kotlin 타입이 없으면 wire 타입을 그대로 쓴다.
public struct TypeMapping: Equatable, Sendable {
    public let swiftType: String
    public let wire: MappedWireType
    public let swiftEncode: String
    public let swiftDecode: String
    public let tsType: String?
    public let kotlinType: String?
    public let kotlinEncode: String?
    public let kotlinDecode: String?

    public init(
        swiftType: String,
        wire: MappedWireType,
        swiftEncode: String,
        swiftDecode: String,
        tsType: String? = nil,
        kotlinType: String? = nil,
        kotlinEncode: String? = nil,
        kotlinDecode: String? = nil
    ) {
        self.swiftType = swiftType
        self.wire = wire
        self.swiftEncode = swiftEncode
        self.swiftDecode = swiftDecode
        self.tsType = tsType
        self.kotlinType = kotlinType
        self.kotlinEncode = kotlinEncode
        self.kotlinDecode = kotlinDecode
    }
}

public enum TypeMapError: Error, Equatable, CustomStringConvertible {
    case invalidJSON
    case invalidEntry(type: String, reason: String)

    public var description: String {
        switch self {
        case .invalidJSON:
            return "--type-map: JSON 객체 {\"types\": {...}}가 아닙니다."
        case .invalidEntry(let type, let reason):
            return "--type-map: '\(type)' 항목이 잘못됐습니다. \(reason)"
        }
    }
}

public enum TypeMap {
    /// `{"types": {"Money": {"wire": "string", "swift": {"encode": "$0.text", "decode": "Money(text: $0)"},
    /// "ts": "string", "kotlin": {"type": "java.math.BigDecimal", "encode": "$0.toPlainString()", "decode": "java.math.BigDecimal($0)"}}}}`
    public static func parse(_ text: String) throws(TypeMapError) -> [String: TypeMapping] {
        guard let root = try? JSONValue.parse(text),
              case .object(let rootMap) = root,
              case .object(let types)? = rootMap["types"]
        else { throw .invalidJSON }
        var result: [String: TypeMapping] = [:]
        for (name, value) in types {
            result[name] = try entry(name: name, value: value)
        }
        return result
    }

    private static func entry(name: String, value: JSONValue) throws(TypeMapError) -> TypeMapping {
        guard case .object(let map) = value else { throw .invalidEntry(type: name, reason: "객체여야 합니다.") }
        guard case .string(let wireName)? = map["wire"], let wire = MappedWireType(rawValue: wireName) else {
            throw .invalidEntry(type: name, reason: "wire는 string·number·bool 중 하나여야 합니다.")
        }
        guard case .object(let swift)? = map["swift"],
              case .string(let encode)? = swift["encode"],
              case .string(let decode)? = swift["decode"]
        else { throw .invalidEntry(type: name, reason: "swift.encode·swift.decode 문자열이 필요합니다.") }
        var tsType: String?
        if let ts = map["ts"] {
            guard case .string(let type) = ts else { throw .invalidEntry(type: name, reason: "ts는 문자열이어야 합니다.") }
            tsType = type
        }
        var kotlin: (type: String, encode: String, decode: String)?
        if let value = map["kotlin"] {
            guard case .object(let k) = value,
                  case .string(let type)? = k["type"],
                  case .string(let encode)? = k["encode"],
                  case .string(let decode)? = k["decode"]
            else { throw .invalidEntry(type: name, reason: "kotlin은 type·encode·decode 문자열을 가진 객체여야 합니다.") }
            kotlin = (type, encode, decode)
        }
        return TypeMapping(
            swiftType: name,
            wire: wire,
            swiftEncode: encode,
            swiftDecode: decode,
            tsType: tsType,
            kotlinType: kotlin?.type,
            kotlinEncode: kotlin?.encode,
            kotlinDecode: kotlin?.decode
        )
    }
}

extension String {
    /// 변환 템플릿의 `$0`을 식으로 바꾼다.
    func applyingTemplate(to expr: String) -> String {
        split(separator: "$0", omittingEmptySubsequences: false).joined(separator: "(\(expr))")
    }
}
