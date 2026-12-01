/// 경계를 그대로 건너는 값 타입. `rawValue`는 Swift 소스에 쓰인 타입 이름이다.
public enum BridgePrimitive: String, Equatable, Sendable, CaseIterable {
    case bool = "Bool"
    case int = "Int"
    case int8 = "Int8"
    case int16 = "Int16"
    case int32 = "Int32"
    case int64 = "Int64"
    case uint8 = "UInt8"
    case uint16 = "UInt16"
    case uint32 = "UInt32"
    case float = "Float"
    case double = "Double"
    case string = "String"
    /// epoch 밀리초 정수로 보낸다.
    case date = "Date"
    /// `absoluteString`으로 보낸다.
    case url = "URL"
    /// `uuidString`으로 보낸다.
    case uuid = "UUID"
    /// Base64 문자열로 보낸다.
    case data = "Data"

    /// Foundation(또는 FoundationEssentials)이 있어야 다룰 수 있는 타입인지.
    public var needsFoundation: Bool {
        switch self {
        case .date, .url, .uuid, .data: true
        default: false
        }
    }
}

public indirect enum BridgeType: Equatable, Sendable {
    case primitive(BridgePrimitive)
    case optional(BridgeType)
    case array(BridgeType)
    /// `Set<T>`. JSON 배열로 보낸다.
    case set(BridgeType)
    /// `[String: V]`. JSON 객체로 보낸다.
    case dictionary(BridgeType)
    case named(String)

    /// 이 타입 안에 Foundation 타입이 있는지.
    public var needsFoundation: Bool {
        switch self {
        case .primitive(let p): p.needsFoundation
        case .optional(let inner), .array(let inner), .set(let inner), .dictionary(let inner): inner.needsFoundation
        case .named: false
        }
    }
}

public struct ValueField: Equatable, Sendable {
    public let name: String
    public let type: BridgeType

    public init(name: String, type: BridgeType) {
        self.name = name
        self.type = type
    }
}

public struct EnumParam: Equatable, Sendable {
    public let label: String?
    public let name: String
    public let type: BridgeType

    public init(label: String?, name: String, type: BridgeType) {
        self.label = label
        self.name = name
        self.type = type
    }
}

public struct EnumCaseSpec: Equatable, Sendable {
    public let name: String
    public let params: [EnumParam]
    /// raw 값 enum일 때 이 case의 raw 값. String이면 따옴표 없는 문자열, Int면 숫자 문자열.
    public let rawValue: String?

    public init(name: String, params: [EnumParam] = [], rawValue: String? = nil) {
        self.name = name
        self.params = params
        self.rawValue = rawValue
    }
}

public struct StructSpec: Equatable, Sendable {
    public let fullName: String
    public let simpleName: String
    public let fields: [ValueField]

    public init(fullName: String, simpleName: String, fields: [ValueField]) {
        self.fullName = fullName
        self.simpleName = simpleName
        self.fields = fields
    }
}

/// raw 값 enum의 raw 타입.
public enum RawValueType: String, Equatable, Sendable {
    case string = "String"
    case int = "Int"
}

public struct EnumSpec: Equatable, Sendable {
    public let fullName: String
    public let simpleName: String
    public let cases: [EnumCaseSpec]
    /// `enum X: String`, `enum X: Int`이면 그 타입. 이때 wire 값은 case 이름이 아니라 raw 값이다.
    public let rawType: RawValueType?

    public var isSimple: Bool {
        cases.allSatisfy { $0.params.isEmpty }
    }

    public init(fullName: String, simpleName: String, cases: [EnumCaseSpec], rawType: RawValueType? = nil) {
        self.fullName = fullName
        self.simpleName = simpleName
        self.cases = cases
        self.rawType = rawType
    }

    /// 단순 enum 한 case의 wire 값. raw 값 enum이면 raw 값, 아니면 case 이름.
    public func wireValue(of enumCase: EnumCaseSpec) -> String {
        enumCase.rawValue ?? enumCase.name
    }
}

public enum NamedTypeSpec: Equatable, Sendable {
    case `struct`(StructSpec)
    case `enum`(EnumSpec)

    public var fullName: String {
        switch self {
        case .struct(let s): return s.fullName
        case .enum(let e): return e.fullName
        }
    }

    public var simpleName: String {
        switch self {
        case .struct(let s): return s.simpleName
        case .enum(let e): return e.simpleName
        }
    }
}

public struct FeatureSpec: Equatable, Sendable {
    public let featureName: String
    public let interfaceModule: String
    public let stateTypeName: String
    public let actionTypeName: String
    public let stateFields: [ValueField]
    public let actions: [EnumCaseSpec]
    public let hasChildSlots: Bool

    public init(
        featureName: String,
        interfaceModule: String,
        stateTypeName: String,
        actionTypeName: String,
        stateFields: [ValueField],
        actions: [EnumCaseSpec],
        hasChildSlots: Bool
    ) {
        self.featureName = featureName
        self.interfaceModule = interfaceModule
        self.stateTypeName = stateTypeName
        self.actionTypeName = actionTypeName
        self.stateFields = stateFields
        self.actions = actions
        self.hasChildSlots = hasChildSlots
    }
}

public struct BridgeSchema: Equatable, Sendable {
    public let features: [FeatureSpec]
    public let namedTypes: [String: NamedTypeSpec]
    public let orderedTypeNames: [String]
    public let importedModules: [String]

    public init(
        features: [FeatureSpec],
        namedTypes: [String: NamedTypeSpec],
        orderedTypeNames: [String],
        importedModules: [String]
    ) {
        self.features = features
        self.namedTypes = namedTypes
        self.orderedTypeNames = orderedTypeNames
        self.importedModules = importedModules
    }

    /// 생성 코드가 Foundation을 가져와야 하는지.
    public var needsFoundation: Bool {
        let featureTypes = features.flatMap { feature in
            feature.stateFields.map(\.type) + feature.actions.flatMap { $0.params.map(\.type) }
        }
        let namedTypes = namedTypes.values.flatMap { spec -> [BridgeType] in
            switch spec {
            case .struct(let s): s.fields.map(\.type)
            case .enum(let e): e.cases.flatMap { $0.params.map(\.type) }
            }
        }
        return (featureTypes + namedTypes).contains(where: \.needsFoundation)
    }
}

public enum BridgeGenError: Error, Equatable, CustomStringConvertible {
    case missingViewState(feature: String)
    case missingViewAction(feature: String)
    case unsupportedType(context: String, typeName: String)
    case unresolvedType(context: String, typeName: String)
    case unsupportedDictionaryKey(context: String, keyType: String)
    case unsupportedRawValue(context: String, rawValue: String)

    public var description: String {
        switch self {
        case .missingViewState(let feature):
            return "\(feature): \(feature)ViewState struct를 찾을 수 없습니다."
        case .missingViewAction(let feature):
            return "\(feature): \(feature)ViewAction enum을 찾을 수 없습니다."
        case .unsupportedType(let context, let typeName):
            return "\(context): 지원하지 않는 경계 타입 '\(typeName)'. \(Self.hint(for: typeName))"
        case .unresolvedType(let context, let typeName):
            return "\(context): 타입 '\(typeName)' 정의를 찾을 수 없습니다."
        case .unsupportedDictionaryKey(let context, let keyType):
            return "\(context): 딕셔너리 키는 String만 지원합니다('\(keyType)')."
        case .unsupportedRawValue(let context, let rawValue):
            return "\(context): raw 값 '\(rawValue)'을 해석할 수 없습니다. 문자열·정수 리터럴만 지원합니다."
        }
    }

    private static func hint(for typeName: String) -> String {
        if typeName.hasPrefix("(") && typeName.contains("->") {
            return "클로저는 데이터가 아니라 경계를 건널 수 없습니다."
        }
        if typeName.hasPrefix("(") {
            return "튜플은 TS·Kotlin에 대응 타입이 없습니다. struct로 바꾸세요."
        }
        if typeName.hasPrefix("any ") || typeName.hasPrefix("some ") {
            return "프로토콜 타입은 경계를 건널 수 없습니다. 값 타입으로 바꾸세요."
        }
        return "값 타입(struct·enum)과 지원 기본 타입만 경계를 건널 수 있습니다."
    }
}
