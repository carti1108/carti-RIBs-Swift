/// 경계를 그대로 건너는 값 타입. `rawValue`는 Swift 소스에 쓰인 타입 이름이다.
public enum BridgePrimitive: String, Equatable, Sendable, CaseIterable {
    case bool = "Bool"
    case int = "Int"
    case int8 = "Int8"
    case int16 = "Int16"
    case int32 = "Int32"
    /// wire에서는 10진 문자열이다(JS number의 정밀도 2^53을 넘으므로).
    case int64 = "Int64"
    case uint8 = "UInt8"
    case uint16 = "UInt16"
    case uint32 = "UInt32"
    /// wire에서는 10진 문자열이다.
    case uint64 = "UInt64"
    case float = "Float"
    case double = "Double"
    case string = "String"
    /// wire에서는 `description` 문자열이다(소수점은 `.`, 지수 없음).
    case decimal = "Decimal"
    /// epoch 밀리초 정수로 보낸다.
    case date = "Date"
    /// `absoluteString`으로 보낸다.
    case url = "URL"
    /// `uuidString`으로 보낸다.
    case uuid = "UUID"
    /// Base64 문자열로 보낸다.
    case data = "Data"

    /// 스키마 JSON과 명세가 쓰는 언어 중립 이름(ADR-0040). Swift `Int`는 `int32`다.
    public var neutralName: String {
        switch self {
        case .bool: "bool"
        case .int, .int32: "int32"
        case .int8: "int8"
        case .int16: "int16"
        case .int64: "int64"
        case .uint8: "uint8"
        case .uint16: "uint16"
        case .uint32: "uint32"
        case .uint64: "uint64"
        case .float: "float32"
        case .double: "float64"
        case .string: "string"
        case .decimal: "decimal"
        case .date: "timestamp-ms"
        case .url: "url"
        case .uuid: "uuid"
        case .data: "bytes"
        }
    }

    /// Foundation(또는 FoundationEssentials)이 있어야 다룰 수 있는 타입인지.
    public var needsFoundation: Bool {
        switch self {
        case .date, .url, .uuid, .data, .decimal: true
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
    /// `[K: V]`. 키가 `String`·String raw 값 enum이면 JSON 객체, 그 밖이면 `[{key, value}]` 배열로 보낸다.
    case dictionary(key: BridgeType, value: BridgeType)
    case named(String)
    /// `--type-map`으로 wire 형태를 정한 사용자 타입. 값은 Swift 타입 이름이다.
    case mapped(String)

    /// 이 타입 안에 Foundation 타입이 있는지.
    public var needsFoundation: Bool {
        switch self {
        case .primitive(let p): p.needsFoundation
        case .optional(let inner), .array(let inner), .set(let inner): inner.needsFoundation
        case .dictionary(let key, let value): key.needsFoundation || value.needsFoundation
        case .named, .mapped: false
        }
    }
}

/// 딕셔너리를 wire에 쓰는 방식.
public enum DictionaryWireShape: Equatable, Sendable {
    /// `String` 키. JSON 객체.
    case object
    /// String raw 값 enum 키. 키가 raw 값인 JSON 객체.
    case stringEnumObject(enumName: String)
    /// 그 밖의 키. `[{"key": k, "value": v}]` 배열.
    case entries
}

extension BridgeSchema {
    public func dictionaryShape(key: BridgeType) -> DictionaryWireShape {
        switch key {
        case .primitive(.string):
            return .object
        case .named(let fullName):
            if case .enum(let e) = namedTypes[fullName], e.rawType == .string {
                return .stringEnumObject(enumName: fullName)
            }
            return .entries
        default:
            return .entries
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
    /// 제네릭 struct를 특수화한 타입 인자. 필드에는 이미 채워져 있다(ADR-0040).
    public let genericArguments: [BridgeType]

    public init(fullName: String, simpleName: String, fields: [ValueField], genericArguments: [BridgeType] = []) {
        self.fullName = fullName
        self.simpleName = simpleName
        self.fields = fields
        self.genericArguments = genericArguments
    }
}

/// raw 값 enum의 raw 타입.
public enum RawValueType: String, Equatable, Sendable {
    case string = "String"
    case int = "Int"

    /// 스키마 JSON이 쓰는 중립 이름. raw 값의 `Int`도 wire에서는 `int32`다.
    public var neutralName: String {
        switch self {
        case .string: BridgePrimitive.string.neutralName
        case .int: BridgePrimitive.int.neutralName
        }
    }
}

public struct EnumSpec: Equatable, Sendable {
    public let fullName: String
    public let simpleName: String
    public let cases: [EnumCaseSpec]
    /// `enum X: String`, `enum X: Int`이면 그 타입. 이때 wire 값은 case 이름이 아니라 raw 값이다.
    public let rawType: RawValueType?
    /// 제네릭 enum을 특수화한 타입 인자. 연관값에는 이미 채워져 있다(ADR-0040).
    public let genericArguments: [BridgeType]

    public var isSimple: Bool {
        cases.allSatisfy { $0.params.isEmpty }
    }

    public init(
        fullName: String,
        simpleName: String,
        cases: [EnumCaseSpec],
        rawType: RawValueType? = nil,
        genericArguments: [BridgeType] = []
    ) {
        self.fullName = fullName
        self.simpleName = simpleName
        self.cases = cases
        self.rawType = rawType
        self.genericArguments = genericArguments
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

    public var genericArguments: [BridgeType] {
        switch self {
        case .struct(let s): return s.genericArguments
        case .enum(let e): return e.genericArguments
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
    /// 자식 화면을 둘 슬롯 이름(`<Feature>Slot`의 case, 선언 순서). 없으면 자식이 없는 피처다(#46).
    public let slots: [String]

    public init(
        featureName: String,
        interfaceModule: String,
        stateTypeName: String,
        actionTypeName: String,
        stateFields: [ValueField],
        actions: [EnumCaseSpec],
        slots: [String] = []
    ) {
        self.featureName = featureName
        self.interfaceModule = interfaceModule
        self.stateTypeName = stateTypeName
        self.actionTypeName = actionTypeName
        self.stateFields = stateFields
        self.actions = actions
        self.slots = slots
    }
}

/// 셸 기능 메서드 하나(ADR-0043). `async throws(E) -> R` 꼴이고, 인자는 이름(`name`)을 키로 `args`에 들어간다.
public struct ShellMethodSpec: Equatable, Sendable {
    public let name: String
    /// `label`은 Swift 인자 라벨(`_`면 nil), `name`은 wire 키다.
    public let params: [EnumParam]
    /// 반환 타입. 없으면 nil(성공 결과에 `value`가 없다).
    public let returnType: BridgeType?
    /// 던지는 오류 enum의 이름. `failure.error`는 늘 `{"kind": …}` 객체다.
    public let errorType: String

    public init(name: String, params: [EnumParam], returnType: BridgeType?, errorType: String) {
        self.name = name
        self.params = params
        self.returnType = returnType
        self.errorType = errorType
    }
}

/// `ShellProvided`를 따르는 프로토콜 하나. 이름이 wire `request.port`다.
public struct ShellCapabilitySpec: Equatable, Sendable {
    public let name: String
    public let methods: [ShellMethodSpec]

    public init(name: String, methods: [ShellMethodSpec]) {
        self.name = name
        self.methods = methods
    }
}

public struct BridgeSchema: Equatable, Sendable {
    public let features: [FeatureSpec]
    /// 셸 기능(#45). 선언 순서다.
    public let shellCapabilities: [ShellCapabilitySpec]
    public let namedTypes: [String: NamedTypeSpec]
    public let orderedTypeNames: [String]
    public let importedModules: [String]
    /// 계약이 실제로 쓰는 `--type-map` 항목.
    public let typeMappings: [String: TypeMapping]

    public init(
        features: [FeatureSpec],
        namedTypes: [String: NamedTypeSpec],
        orderedTypeNames: [String],
        importedModules: [String],
        typeMappings: [String: TypeMapping] = [:],
        shellCapabilities: [ShellCapabilitySpec] = []
    ) {
        self.features = features
        self.shellCapabilities = shellCapabilities
        self.namedTypes = namedTypes
        self.orderedTypeNames = orderedTypeNames
        self.importedModules = importedModules
        self.typeMappings = typeMappings
    }

    /// 생성 코드가 Foundation을 가져와야 하는지.
    public var needsFoundation: Bool {
        let screenTypes: [BridgeType] = features.flatMap { feature in
            feature.stateFields.map(\.type) + feature.actions.flatMap { $0.params.map(\.type) }
        }
        let shellTypes: [BridgeType] = shellCapabilities.flatMap(\.methods).flatMap { method -> [BridgeType] in
            method.params.map(\.type) + (method.returnType.map { [$0] } ?? [])
        }
        let featureTypes = screenTypes + shellTypes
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
    /// 제네릭 타입을 계약 안에서 다른 타입 인자로 또 썼다(ADR-0040). `first`·`second`는 Swift 표기다.
    case conflictingGenericArguments(context: String, typeName: String, first: String, second: String)
    /// 제네릭 타입의 타입 인자 수가 선언과 다르다. 인자 없이 쓴 경우도 여기다.
    case genericArgumentCount(context: String, typeName: String, expected: Int, actual: Int)
    /// wire가 쓰는 이름(`kind`)을 연관값 이름으로 썼다.
    case reservedName(context: String, name: String)
    /// `<Feature>Slot` enum을 슬롯 이름으로 읽을 수 없다(#46).
    case invalidSlot(feature: String, reason: String)
    /// `ShellProvided` 프로토콜을 셸 기능으로 읽을 수 없다(ADR-0043).
    case invalidShellCapability(name: String, reason: String)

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
            return "\(context): 딕셔너리 키 '\(keyType)'를 쓸 수 없습니다. 기본 타입·값 타입만 키가 될 수 있습니다."
        case .unsupportedRawValue(let context, let rawValue):
            return "\(context): raw 값 '\(rawValue)'을 해석할 수 없습니다. 문자열·정수 리터럴만 지원합니다."
        case .conflictingGenericArguments(let context, let typeName, let first, let second):
            return "\(context): 제네릭 타입 '\(typeName)'을 '\(first)'와 '\(second)'로 함께 쓸 수 없습니다. 생성물 이름이 '\(typeName)' 하나라 타입 인자 조합은 하나만 됩니다. 하나를 구체 타입으로 바꾸세요."
        case .genericArgumentCount(let context, let typeName, let expected, let actual):
            return "\(context): 제네릭 타입 '\(typeName)'은 타입 인자 \(expected)개가 필요한데 \(actual)개를 받았습니다."
        case .reservedName(let context, let name):
            return "\(context): 연관값 이름 '\(name)'은 wire의 판별 필드와 겹칩니다. 이름을 바꾸세요."
        case .invalidSlot(let feature, let reason):
            return "\(feature)Slot: \(reason) 슬롯은 연관값 없는 case만, raw 타입은 없거나 String만 쓸 수 있습니다."
        case .invalidShellCapability(let name, let reason):
            return "\(name): \(reason) 셸 기능 메서드는 `async throws(E) -> R` 꼴이고 E는 enum이어야 합니다(ADR-0043)."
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
