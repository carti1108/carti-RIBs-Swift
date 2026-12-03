import SwiftParser
import SwiftSyntax

public struct FeatureInput: Sendable {
    public let featureName: String
    public let interfaceModule: String
    public let interfaceSource: String

    public init(featureName: String, interfaceModule: String, interfaceSource: String) {
        self.featureName = featureName
        self.interfaceModule = interfaceModule
        self.interfaceSource = interfaceSource
    }
}

/// 선언에서 읽은 필드. 타입은 아직 해석하지 않았다.
struct RawField {
    let name: String
    let type: TypeSyntax
}

struct RawParam {
    let label: String?
    let name: String
    let type: TypeSyntax
}

struct RawCase {
    let name: String
    let params: [RawParam]
    let rawValue: String?
}

public enum ContractParser {
    public static func parseSchema(
        features inputs: [FeatureInput],
        modelSources: [String],
        extraImports: [String] = [],
        typeMap: [String: TypeMapping] = [:]
    ) throws -> BridgeSchema {
        var declarations: [String: TypeDeclaration] = [:]
        var imports: Set<String> = Set(extraImports)
        var shellDecls: [ProtocolDeclSyntax] = []

        for source in modelSources {
            let tree = Parser.parse(source: source)
            collectImports(from: tree, into: &imports)
            collectNamedTypes(in: tree.statements, scope: [], into: &declarations)
            shellDecls += shellProtocols(in: tree)
        }

        var parsedFeatures: [FeatureSpec] = []
        var specializations: [String: [BridgeType]] = [:]
        for input in inputs {
            let tree = Parser.parse(source: input.interfaceSource)
            collectImports(from: tree, into: &imports)
            imports.insert(input.interfaceModule)
            collectNamedTypes(in: tree.statements, scope: [], into: &declarations)
            shellDecls += shellProtocols(in: tree)

            let stateName = "\(input.featureName)ViewState"
            let actionName = "\(input.featureName)ViewAction"

            guard case .struct(let stateDecl) = declarations[stateName] else {
                throw BridgeGenError.missingViewState(feature: input.featureName)
            }
            guard case .enum(let actionDecl) = declarations[actionName] else {
                throw BridgeGenError.missingViewAction(feature: input.featureName)
            }
            let stateFields = parseStructFields(stateDecl)
            let actionCases = try parseEnumCases(actionDecl, rawType: nil, context: actionName)

            let slots = try parseSlots(feature: input.featureName, declarations: declarations)

            var resolver = TypeResolver(declarations: declarations, typeMap: typeMap)
            resolver.adopt(specializations)
            let resolvedFields = try stateFields.map { field in
                ValueField(
                    name: field.name,
                    type: try resolver.resolve(field.type, in: ResolveContext(
                        scope: [stateName],
                        shapeContext: "\(stateName).\(field.name)",
                        nameContext: "\(input.featureName).\(field.name)"
                    ))
                )
            }

            let resolvedActions = try actionCases.map { c in
                EnumCaseSpec(
                    name: c.name,
                    params: try c.params.map { p in
                        EnumParam(
                            label: p.label,
                            name: p.name,
                            type: try resolver.resolve(p.type, in: ResolveContext(
                                scope: [actionName],
                                shapeContext: "\(actionName).\(c.name).\(p.name)",
                                nameContext: "\(input.featureName).\(c.name).\(p.name)"
                            ))
                        )
                    }
                )
            }
            specializations = resolver.specializations

            parsedFeatures.append(FeatureSpec(
                featureName: input.featureName,
                interfaceModule: input.interfaceModule,
                stateTypeName: stateName,
                actionTypeName: actionName,
                stateFields: resolvedFields,
                actions: resolvedActions,
                slots: slots
            ))
        }

        var shellResolver = TypeResolver(declarations: declarations, typeMap: typeMap)
        shellResolver.adopt(specializations)
        let capabilities = try shellDecls.map { try parseShellCapability($0, resolver: &shellResolver) }
        specializations = shellResolver.specializations

        // Collect transitive dependencies from all feature stateFields and actions
        var usedTypes: [String: NamedTypeSpec] = [:]
        var orderedNames: [String] = []
        var visiting: Set<String> = []
        var usedMappings: [String: TypeMapping] = [:]
        var finalResolver = TypeResolver(declarations: declarations, typeMap: typeMap)
        finalResolver.adopt(specializations)

        func visitType(_ type: BridgeType, context: String) throws {
            switch type {
            case .primitive:
                return
            case .mapped(let name):
                usedMappings[name] = typeMap[name]
            case .optional(let inner), .array(let inner), .set(let inner):
                try visitType(inner, context: context)
            case .dictionary(let key, let value):
                try visitType(key, context: context)
                try visitType(value, context: context)
            case .named(let fullName):
                if usedTypes[fullName] != nil || visiting.contains(fullName) { return }
                guard let declaration = declarations[fullName] else {
                    throw BridgeGenError.unresolvedType(context: context, typeName: fullName)
                }
                visiting.insert(fullName)
                let spec = try resolveDeclaration(declaration, fullName: fullName)
                visiting.remove(fullName)
                usedTypes[fullName] = spec
                orderedNames.append(fullName)
            }
        }

        /// 선언의 필드·연관값을 해석한다. 제네릭이면 처음 쓰인 타입 인자로 채운다.
        func resolveDeclaration(_ declaration: TypeDeclaration, fullName: String) throws -> NamedTypeSpec {
            let arguments = finalResolver.specializations[fullName] ?? []
            let substitutions = Dictionary(uniqueKeysWithValues: zip(declaration.genericParameterNames, arguments))
            let scope = fullName.split(separator: ".").map(String.init)
            func resolved(_ syntax: TypeSyntax, _ context: String) throws -> BridgeType {
                let type = try finalResolver.resolve(syntax, in: ResolveContext(scope: scope, substitutions: substitutions, context: context))
                try visitType(type, context: context)
                return type
            }
            switch declaration {
            case .struct(let decl):
                let fields = try parseStructFields(decl).map { f in
                    ValueField(name: f.name, type: try resolved(f.type, "\(fullName).\(f.name)"))
                }
                return .struct(StructSpec(fullName: fullName, simpleName: decl.name.text, fields: fields, genericArguments: arguments))
            case .enum(let decl):
                let rawType = rawType(of: decl)
                let cases = try parseEnumCases(decl, rawType: rawType, context: fullName).map { c in
                    EnumCaseSpec(
                        name: c.name,
                        params: try c.params.map { p in
                            EnumParam(label: p.label, name: p.name, type: try resolved(p.type, "\(fullName).\(c.name).\(p.name)"))
                        },
                        rawValue: c.rawValue
                    )
                }
                return .enum(EnumSpec(fullName: fullName, simpleName: decl.name.text, cases: cases, rawType: rawType, genericArguments: arguments))
            }
        }

        for feature in parsedFeatures {
            for field in feature.stateFields {
                try visitType(field.type, context: "\(feature.stateTypeName).\(field.name)")
            }
            for action in feature.actions {
                for param in action.params {
                    try visitType(param.type, context: "\(feature.actionTypeName).\(action.name).\(param.name)")
                }
            }
        }

        for capability in capabilities {
            for method in capability.methods {
                let context = "\(capability.name).\(method.name)"
                for param in method.params {
                    try visitType(param.type, context: "\(context).\(param.name)")
                }
                if let returnType = method.returnType {
                    try visitType(returnType, context: "\(context).return")
                }
                try visitType(.named(method.errorType), context: "\(context).error")
            }
        }
        try checkShellErrors(capabilities, namedTypes: usedTypes)

        imports.remove("RIBs")
        // 생성 코드는 RIBsChannel에서 필요한 타입만 골라 가져온다. 모듈 전체를 가져오면 계약의 `Channel` 같은 이름과 겹친다.
        imports.remove("RIBsChannel")
        return BridgeSchema(
            features: parsedFeatures,
            namedTypes: usedTypes,
            orderedTypeNames: orderedNames,
            importedModules: imports.sorted(),
            typeMappings: usedMappings,
            shellCapabilities: capabilities
        )
    }

    private static func collectImports(from tree: SourceFileSyntax, into imports: inout Set<String>) {
        for item in tree.statements {
            if let importDecl = item.item.as(ImportDeclSyntax.self),
               let first = importDecl.path.first?.name.text {
                imports.insert(first)
            }
        }
    }

    private static func collectNamedTypes(
        in statements: CodeBlockItemListSyntax,
        scope: [String],
        into target: inout [String: TypeDeclaration]
    ) {
        for item in statements {
            collectDecl(Syntax(item.item), scope: scope, into: &target)
        }
    }

    private static func collectMemberTypes(
        in members: MemberBlockItemListSyntax,
        scope: [String],
        into target: inout [String: TypeDeclaration]
    ) {
        for member in members {
            collectDecl(Syntax(member.decl), scope: scope, into: &target)
        }
    }

    /// 선언만 모은다. 필드·case는 화면 계약에서 닿을 때 `parse(_:fullName:)`가 해석한다.
    private static func collectDecl(
        _ syntax: Syntax,
        scope: [String],
        into target: inout [String: TypeDeclaration]
    ) {
        if let structDecl = syntax.as(StructDeclSyntax.self) {
            let name = structDecl.name.text
            target[(scope + [name]).joined(separator: ".")] = .struct(structDecl)
            collectMemberTypes(in: structDecl.memberBlock.members, scope: scope + [name], into: &target)
        } else if let enumDecl = syntax.as(EnumDeclSyntax.self) {
            let name = enumDecl.name.text
            target[(scope + [name]).joined(separator: ".")] = .enum(enumDecl)
            collectMemberTypes(in: enumDecl.memberBlock.members, scope: scope + [name], into: &target)
        }
    }

    private static func parseStructFields(_ structDecl: StructDeclSyntax) -> [RawField] {
        var fields: [RawField] = []
        for member in structDecl.memberBlock.members {
            guard let varDecl = member.decl.as(VariableDeclSyntax.self) else { continue }
            let isStatic = varDecl.modifiers.contains {
                $0.name.text == "static" || $0.name.text == "class"
            }
            if isStatic { continue }

            for binding in varDecl.bindings {
                if binding.accessorBlock != nil { continue }
                guard let name = binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text,
                      let typeSyntax = binding.typeAnnotation?.type else {
                    continue
                }
                fields.append(RawField(name: name, type: typeSyntax))
            }
        }
        return fields
    }

    /// `<Feature>Slot` enum의 case를 슬롯 이름으로 읽는다. String raw 값이 있으면 그 값이 wire 이름이다(#46).
    private static func parseSlots(feature: String, declarations: [String: TypeDeclaration]) throws -> [String] {
        guard case .enum(let slotDecl) = declarations["\(feature)Slot"] else { return [] }
        let rawType = rawType(of: slotDecl)
        if rawType == .int {
            throw BridgeGenError.invalidSlot(feature: feature, reason: "raw 타입이 Int입니다.")
        }
        let cases = try parseEnumCases(slotDecl, rawType: rawType, context: "\(feature)Slot")
        if let withParams = cases.first(where: { !$0.params.isEmpty }) {
            throw BridgeGenError.invalidSlot(feature: feature, reason: "case '\(withParams.name)'에 연관값이 있습니다.")
        }
        let names = cases.map { $0.rawValue ?? $0.name }
        if let duplicate = names.first(where: { name in names.filter { $0 == name }.count > 1 }) {
            throw BridgeGenError.invalidSlot(feature: feature, reason: "슬롯 이름 '\(duplicate)'이 두 번 나옵니다.")
        }
        return names
    }

    /// wire에서 연관값 enum의 판별 필드로 쓰는 이름. 연관값 이름으로 쓸 수 없다(ADR-0040).
    private static let discriminator = "kind"

    private static func parseEnumCases(
        _ enumDecl: EnumDeclSyntax,
        rawType: RawValueType?,
        context: String
    ) throws -> [RawCase] {
        var cases: [RawCase] = []
        for member in enumDecl.memberBlock.members {
            guard let caseDecl = member.decl.as(EnumCaseDeclSyntax.self) else { continue }
            for element in caseDecl.elements {
                let caseName = element.name.text
                let raw = try rawType.map {
                    try rawValue(of: element, rawType: $0, previous: cases.last?.rawValue, context: "\(context).\(caseName)")
                }
                var params: [RawParam] = []
                if let paramList = element.parameterClause?.parameters {
                    for (idx, param) in paramList.enumerated() {
                        let rawFirst = param.firstName?.text
                        let rawSecond = param.secondName?.text
                        let label: String? = (rawFirst == "_" || rawFirst == nil) ? nil : rawFirst
                        let paramName = rawSecond ?? (rawFirst == "_" ? nil : rawFirst) ?? (paramList.count == 1 ? "value" : "arg\(idx)")
                        if paramName == discriminator {
                            throw BridgeGenError.reservedName(context: "\(context).\(caseName)", name: paramName)
                        }
                        params.append(RawParam(label: label, name: paramName, type: param.type))
                    }
                }
                cases.append(RawCase(name: caseName, params: params, rawValue: raw))
            }
        }
        return cases
    }

    /// `enum X: String`·`enum X: Int`의 raw 타입. Swift 규칙상 raw 타입은 상속 목록 맨 앞이다.
    private static func rawType(of enumDecl: EnumDeclSyntax) -> RawValueType? {
        guard let first = enumDecl.inheritanceClause?.inheritedTypes.first?.type.trimmedDescription else { return nil }
        return RawValueType(rawValue: first)
    }

    /// case의 raw 값. 생략하면 String은 case 이름, Int는 앞 case 값 + 1(첫 case는 0)이다.
    private static func rawValue(
        of element: EnumCaseElementSyntax,
        rawType: RawValueType,
        previous: String?,
        context: String
    ) throws -> String {
        guard let expr = element.rawValue?.value else {
            switch rawType {
            case .string: return element.name.text
            case .int: return String((previous.flatMap { Int($0) } ?? -1) + 1)
            }
        }
        switch rawType {
        case .string:
            guard let literal = expr.as(StringLiteralExprSyntax.self),
                  literal.segments.count == 1,
                  let segment = literal.segments.first?.as(StringSegmentSyntax.self) else {
                throw BridgeGenError.unsupportedRawValue(context: context, rawValue: expr.trimmedDescription)
            }
            return segment.content.text
        case .int:
            guard let value = Int(expr.trimmedDescription) else {
                throw BridgeGenError.unsupportedRawValue(context: context, rawValue: expr.trimmedDescription)
            }
            return String(value)
        }
    }
}
