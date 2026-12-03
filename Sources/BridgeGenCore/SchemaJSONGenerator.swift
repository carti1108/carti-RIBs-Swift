/// 파싱한 계약을 언어 중립 JSON으로 쓴다(`--schema-out`). 새 언어 생성기는 이 파일만 읽으면 된다.
///
/// 타입 표기: `{ "primitive": "int64" }`(중립 이름, ADR-0040), `{ "optional": T }`, `{ "array": T }`, `{ "set": T }`,
/// `{ "dictionary": { "key": K, "value": V } }`, `{ "named": "이름" }`, `{ "mapped": "이름" }`.
/// 제네릭 타입은 인자를 채운 필드로 한 번만 나온다. 순서는 생성 순서를 따라 출력이 늘 같다.
public enum SchemaJSONGenerator {
    public static let version = 3

    public static func generate(schema: BridgeSchema) -> String {
        var lines: [String] = []
        lines.append("{")
        lines.append("  \"version\": \(version),")
        lines.append("  \"features\": [")
        for (idx, feature) in schema.features.enumerated() {
            lines.append(contentsOf: featureLines(feature))
            if idx < schema.features.count - 1 { lines[lines.count - 1] += "," }
        }
        lines.append("  ],")
        lines.append("  \"types\": [")
        let types = schema.orderedTypeNames.compactMap { schema.namedTypes[$0] }
        for (idx, spec) in types.enumerated() {
            lines.append(contentsOf: typeLines(spec))
            if idx < types.count - 1 { lines[lines.count - 1] += "," }
        }
        lines.append("  ]")
        // 선택 필드라 셸 기능이 없으면 뺀다(같은 version 안의 추가, ADR-0042·ADR-0043).
        if !schema.shellCapabilities.isEmpty {
            lines[lines.count - 1] += ","
            lines.append("  \"shellCapabilities\": [")
            for (idx, capability) in schema.shellCapabilities.enumerated() {
                lines.append(contentsOf: shellCapabilityLines(capability))
                if idx < schema.shellCapabilities.count - 1 { lines[lines.count - 1] += "," }
            }
            lines.append("  ]")
        }
        lines.append("}")
        return lines.joined(separator: "\n") + "\n"
    }

    private static func featureLines(_ feature: FeatureSpec) -> [String] {
        var lines = ["    {"]
        lines.append("      \"name\": \(string(feature.featureName)),")
        lines.append("      \"interfaceModule\": \(string(feature.interfaceModule)),")
        lines.append("      \"stateType\": \(string(feature.stateTypeName)),")
        lines.append("      \"actionType\": \(string(feature.actionTypeName)),")
        lines.append("      \"slots\": [\(feature.slots.map(string).joined(separator: ", "))],")
        lines.append("      \"stateFields\": [")
        lines.append(contentsOf: joinedItems(feature.stateFields.map(field), indent: "        "))
        lines.append("      ],")
        lines.append("      \"actions\": [")
        lines.append(contentsOf: joinedItems(feature.actions.map(enumCase), indent: "        "))
        lines.append("      ]")
        lines.append("    }")
        return lines
    }

    private static func typeLines(_ spec: NamedTypeSpec) -> [String] {
        var lines = ["    {"]
        lines.append("      \"name\": \(string(spec.fullName)),")
        switch spec {
        case .struct(let s):
            lines.append("      \"kind\": \"struct\",")
            lines.append("      \"fields\": [")
            lines.append(contentsOf: joinedItems(s.fields.map(field), indent: "        "))
            lines.append("      ]")
        case .enum(let e):
            lines.append("      \"kind\": \"enum\",")
            lines.append("      \"rawType\": \(e.rawType.map { string($0.neutralName) } ?? "null"),")
            lines.append("      \"cases\": [")
            lines.append(contentsOf: joinedItems(e.cases.map(enumCase), indent: "        "))
            lines.append("      ]")
        }
        lines.append("    }")
        return lines
    }

    private static func shellCapabilityLines(_ capability: ShellCapabilitySpec) -> [String] {
        let methods = capability.methods.map { method in
            "{ \"name\": \(string(method.name)), \"params\": [\(method.params.map(param).joined(separator: ", "))], "
                + "\"returnType\": \(method.returnType.map(type) ?? "null"), \"errorType\": \(string(method.errorType)) }"
        }
        var lines = ["    {"]
        lines.append("      \"name\": \(string(capability.name)),")
        lines.append("      \"methods\": [")
        lines.append(contentsOf: joinedItems(methods, indent: "        "))
        lines.append("      ]")
        lines.append("    }")
        return lines
    }

    private static func joinedItems(_ items: [String], indent: String) -> [String] {
        items.enumerated().map { idx, item in
            indent + item + (idx < items.count - 1 ? "," : "")
        }
    }

    private static func field(_ field: ValueField) -> String {
        "{ \"name\": \(string(field.name)), \"type\": \(type(field.type)) }"
    }

    private static func enumCase(_ enumCase: EnumCaseSpec) -> String {
        let params = enumCase.params.map(param).joined(separator: ", ")
        let raw = enumCase.rawValue.map { "\"rawValue\": \(string($0)), " } ?? ""
        return "{ \"name\": \(string(enumCase.name)), \(raw)\"params\": [\(params)] }"
    }

    private static func param(_ p: EnumParam) -> String {
        "{ \"label\": \(p.label.map(string) ?? "null"), \"name\": \(string(p.name)), \"type\": \(type(p.type)) }"
    }

    private static func type(_ type: BridgeType) -> String {
        switch type {
        case .primitive(let p): "{ \"primitive\": \(string(p.neutralName)) }"
        case .optional(let inner): "{ \"optional\": \(self.type(inner)) }"
        case .array(let inner): "{ \"array\": \(self.type(inner)) }"
        case .set(let inner): "{ \"set\": \(self.type(inner)) }"
        case .dictionary(let key, let value): "{ \"dictionary\": { \"key\": \(self.type(key)), \"value\": \(self.type(value)) } }"
        case .named(let name): "{ \"named\": \(string(name)) }"
        case .mapped(let name): "{ \"mapped\": \(string(name)) }"
        }
    }

    private static func string(_ value: String) -> String {
        var result = "\""
        for scalar in value.unicodeScalars {
            switch scalar.value {
            case 0x22: result += "\\\""
            case 0x5C: result += "\\\\"
            case 0x0A: result += "\\n"
            case 0x0D: result += "\\r"
            case 0x09: result += "\\t"
            case 0x00..<0x20:
                let hex = String(scalar.value, radix: 16)
                result += "\\u" + String(repeating: "0", count: 4 - hex.count) + hex
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result + "\""
    }
}
