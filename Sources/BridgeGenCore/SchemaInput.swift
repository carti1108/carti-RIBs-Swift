import RIBsChannel

public enum SchemaInputError: Error, Equatable, CustomStringConvertible {
    case invalidJSON
    case unsupportedVersion(Int)
    /// `path`는 문제가 된 자리(예: `features[0].actions[1].params[0].type`)다.
    case invalid(path: String, reason: String)

    public var description: String {
        switch self {
        case .invalidJSON:
            return "--schema-in: JSON 객체가 아닙니다."
        case .unsupportedVersion(let version):
            return "--schema-in: 읽을 수 없는 스키마 version입니다(\(version)). version \(SchemaJSONGenerator.version)만 받습니다(ADR-0042)."
        case .invalid(let path, let reason):
            return "--schema-in: \(path): \(reason)."
        }
    }
}

/// 스키마 JSON(`docs/schema-json.md`)을 생성기 입력으로 읽는다(`--schema-in`, #51).
///
/// Swift 소스가 없는 코어(Kotlin 코어 등)도 스키마만 내면 TS·Kotlin 셸 생성물을 얻는다.
/// Swift 전용 필드는 선택이다. `interfaceModule`이 없으면 빈 문자열, 인자 `label`이 없으면 인자 이름을 쓴다.
/// 매핑 타입(`{"mapped": …}`)은 `typeMap`에 같은 이름의 항목이 있어야 한다.
public enum SchemaInput {
    public static func read(_ text: String, typeMap: [String: TypeMapping] = [:]) throws(SchemaInputError) -> BridgeSchema {
        guard let root = try? JSONValue.parse(text), case .object(let map) = root else { throw .invalidJSON }
        guard case .number(let rawVersion)? = map["version"], let version = Int(rawVersion) else {
            throw .invalid(path: "version", reason: "정수가 필요합니다")
        }
        guard version == SchemaJSONGenerator.version else { throw .unsupportedVersion(version) }

        let typeObjects = try array(map["types"], path: "types")
        let declaredNames = try Set(typeObjects.enumerated().map { idx, value throws(SchemaInputError) in
            try string(object(value, path: "types[\(idx)]")["name"], path: "types[\(idx)].name")
        })
        var reader = Reader(declaredNames: declaredNames, typeMap: typeMap)

        var namedTypes: [String: NamedTypeSpec] = [:]
        var orderedTypeNames: [String] = []
        for (idx, value) in typeObjects.enumerated() {
            let spec = try reader.namedType(value, path: "types[\(idx)]")
            guard namedTypes[spec.fullName] == nil else {
                throw .invalid(path: "types[\(idx)].name", reason: "같은 이름 '\(spec.fullName)'이 두 번 나옵니다")
            }
            namedTypes[spec.fullName] = spec
            orderedTypeNames.append(spec.fullName)
        }
        let features = try array(map["features"], path: "features").enumerated().map { idx, value throws(SchemaInputError) in
            try reader.feature(value, path: "features[\(idx)]")
        }
        // 선택 필드다(ADR-0043). 없으면 셸 기능이 없다.
        let shellObjects = map["shellCapabilities"] == nil ? [] : try array(map["shellCapabilities"], path: "shellCapabilities")
        var shellCapabilities: [ShellCapabilitySpec] = []
        for (idx, value) in shellObjects.enumerated() {
            let capability = try reader.shellCapability(value, path: "shellCapabilities[\(idx)]")
            for (methodIdx, method) in capability.methods.enumerated() {
                guard case .enum? = namedTypes[method.errorType] else {
                    throw .invalid(path: "shellCapabilities[\(idx)].methods[\(methodIdx)].errorType", reason: "'\(method.errorType)'이 types의 enum이 아닙니다")
                }
            }
            shellCapabilities.append(capability)
        }
        return BridgeSchema(
            features: features,
            namedTypes: namedTypes,
            orderedTypeNames: orderedTypeNames,
            importedModules: [],
            typeMappings: typeMap.filter { reader.usedMappings.contains($0.key) },
            shellCapabilities: shellCapabilities
        )
    }

    private struct Reader {
        let declaredNames: Set<String>
        let typeMap: [String: TypeMapping]
        var usedMappings: Set<String> = []

        mutating func feature(_ value: JSONValue, path: String) throws(SchemaInputError) -> FeatureSpec {
            let map = try object(value, path: path)
            let slots = try stringArray(map["slots"], path: "\(path).slots")
            return FeatureSpec(
                featureName: try string(map["name"], path: "\(path).name"),
                interfaceModule: try optionalString(map["interfaceModule"], path: "\(path).interfaceModule") ?? "",
                stateTypeName: try string(map["stateType"], path: "\(path).stateType"),
                actionTypeName: try string(map["actionType"], path: "\(path).actionType"),
                stateFields: try fields(map["stateFields"], path: "\(path).stateFields"),
                actions: try cases(map["actions"], path: "\(path).actions"),
                slots: slots
            )
        }

        mutating func namedType(_ value: JSONValue, path: String) throws(SchemaInputError) -> NamedTypeSpec {
            let map = try object(value, path: path)
            let name = try string(map["name"], path: "\(path).name")
            let simpleName = name.split(separator: ".").last.map(String.init) ?? name
            switch try string(map["kind"], path: "\(path).kind") {
            case "struct":
                return .struct(StructSpec(fullName: name, simpleName: simpleName, fields: try fields(map["fields"], path: "\(path).fields")))
            case "enum":
                let rawType: RawValueType? = switch try optionalString(map["rawType"], path: "\(path).rawType") {
                case nil: nil
                case RawValueType.string.neutralName: .string
                case RawValueType.int.neutralName: .int
                case let other?: throw .invalid(path: "\(path).rawType", reason: "rawType은 string·int32·null 중 하나입니다. '\(other)'")
                }
                return .enum(EnumSpec(fullName: name, simpleName: simpleName, cases: try cases(map["cases"], path: "\(path).cases"), rawType: rawType))
            case let other:
                throw .invalid(path: "\(path).kind", reason: "kind는 struct·enum 중 하나입니다. '\(other)'")
            }
        }

        mutating func fields(_ value: JSONValue?, path: String) throws(SchemaInputError) -> [ValueField] {
            var result: [ValueField] = []
            for (idx, item) in try array(value, path: path).enumerated() {
                let itemPath = "\(path)[\(idx)]"
                let map = try object(item, path: itemPath)
                result.append(ValueField(name: try string(map["name"], path: "\(itemPath).name"), type: try type(map["type"], path: "\(itemPath).type")))
            }
            return result
        }

        mutating func shellCapability(_ value: JSONValue, path: String) throws(SchemaInputError) -> ShellCapabilitySpec {
            let map = try object(value, path: path)
            var methods: [ShellMethodSpec] = []
            for (idx, item) in try array(map["methods"], path: "\(path).methods").enumerated() {
                let itemPath = "\(path).methods[\(idx)]"
                let methodMap = try object(item, path: itemPath)
                let returnType: BridgeType? = switch methodMap["returnType"] {
                case nil, .null?: nil
                case let value?: try type(value, path: "\(itemPath).returnType")
                }
                methods.append(ShellMethodSpec(
                    name: try string(methodMap["name"], path: "\(itemPath).name"),
                    params: try params(methodMap["params"], path: "\(itemPath).params"),
                    returnType: returnType,
                    errorType: try string(methodMap["errorType"], path: "\(itemPath).errorType")
                ))
            }
            return ShellCapabilitySpec(name: try string(map["name"], path: "\(path).name"), methods: methods)
        }

        mutating func params(_ value: JSONValue?, path: String) throws(SchemaInputError) -> [EnumParam] {
            var params: [EnumParam] = []
            for (paramIdx, param) in try array(value, path: path).enumerated() {
                let paramPath = "\(path)[\(paramIdx)]"
                let paramMap = try object(param, path: paramPath)
                let name = try string(paramMap["name"], path: "\(paramPath).name")
                // label 키가 없으면(Kotlin 코어) 이름을 쓴다. null은 Swift의 이름 없는 연관값이다.
                let label = paramMap.keys.contains("label") ? try optionalString(paramMap["label"], path: "\(paramPath).label") : name
                params.append(EnumParam(label: label, name: name, type: try type(paramMap["type"], path: "\(paramPath).type")))
            }
            return params
        }

        mutating func cases(_ value: JSONValue?, path: String) throws(SchemaInputError) -> [EnumCaseSpec] {
            var result: [EnumCaseSpec] = []
            for (idx, item) in try array(value, path: path).enumerated() {
                let itemPath = "\(path)[\(idx)]"
                let map = try object(item, path: itemPath)
                result.append(EnumCaseSpec(
                    name: try string(map["name"], path: "\(itemPath).name"),
                    params: try params(map["params"], path: "\(itemPath).params"),
                    rawValue: try optionalString(map["rawValue"], path: "\(itemPath).rawValue")
                ))
            }
            return result
        }

        mutating func type(_ value: JSONValue?, path: String) throws(SchemaInputError) -> BridgeType {
            let map = try object(value, path: path)
            guard map.count == 1, let (key, inner) = map.first else {
                throw .invalid(path: path, reason: "타입 표기는 키 하나짜리 객체입니다")
            }
            switch key {
            case "primitive":
                let name = try string(inner, path: path)
                guard let primitive = Self.primitives[name] else { throw .invalid(path: path, reason: "모르는 기본형 '\(name)'") }
                return .primitive(primitive)
            case "optional": return .optional(try type(inner, path: path))
            case "array": return .array(try type(inner, path: path))
            case "set": return .set(try type(inner, path: path))
            case "dictionary":
                let entry = try object(inner, path: path)
                return .dictionary(key: try type(entry["key"], path: "\(path).key"), value: try type(entry["value"], path: "\(path).value"))
            case "named":
                let name = try string(inner, path: path)
                guard declaredNames.contains(name) else { throw .invalid(path: path, reason: "types에 없는 타입 '\(name)'") }
                return .named(name)
            case "mapped":
                let name = try string(inner, path: path)
                guard typeMap[name] != nil else { throw .invalid(path: path, reason: "--type-map에 없는 타입 '\(name)'") }
                usedMappings.insert(name)
                return .mapped(name)
            default:
                throw .invalid(path: path, reason: "모르는 타입 표기 '\(key)'")
            }
        }

        /// 중립 이름 → 생성기 기본형. `int32`는 Swift `Int`와 `Int32`가 같은 이름이라 `Int32`로 읽는다.
        /// TS·Kotlin 셸 생성물은 둘을 구별하지 않는다.
        private static let primitives: [String: BridgePrimitive] = Dictionary(
            BridgePrimitive.allCases.filter { $0 != .int }.map { ($0.neutralName, $0) },
            uniquingKeysWith: { first, _ in first }
        )
    }

    private static func object(_ value: JSONValue?, path: String) throws(SchemaInputError) -> [String: JSONValue] {
        guard case .object(let map)? = value else { throw .invalid(path: path, reason: "객체가 필요합니다") }
        return map
    }

    private static func array(_ value: JSONValue?, path: String) throws(SchemaInputError) -> [JSONValue] {
        guard case .array(let items)? = value else { throw .invalid(path: path, reason: "배열이 필요합니다") }
        return items
    }

    private static func string(_ value: JSONValue?, path: String) throws(SchemaInputError) -> String {
        guard case .string(let text)? = value else { throw .invalid(path: path, reason: "문자열이 필요합니다") }
        return text
    }

    private static func optionalString(_ value: JSONValue?, path: String) throws(SchemaInputError) -> String? {
        switch value {
        case nil, .null?: return nil
        case .string(let text)?: return text
        default: throw .invalid(path: path, reason: "문자열이나 null이 필요합니다")
        }
    }

    private static func stringArray(_ value: JSONValue?, path: String) throws(SchemaInputError) -> [String] {
        guard case .array(let items)? = value else { throw .invalid(path: path, reason: "문자열 배열이 필요합니다") }
        var result: [String] = []
        for item in items {
            guard case .string(let text) = item else { throw .invalid(path: path, reason: "문자열 배열이 필요합니다") }
            result.append(text)
        }
        return result
    }
}
