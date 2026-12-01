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

/// 모델 소스에서 모은 타입 선언. 파싱은 화면 계약이 닿을 때 한다.
enum TypeDeclaration {
    case `struct`(StructDeclSyntax)
    case `enum`(EnumDeclSyntax)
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

        for source in modelSources {
            let tree = Parser.parse(source: source)
            collectImports(from: tree, into: &imports)
            collectNamedTypes(in: tree.statements, scope: [], into: &declarations)
        }

        var parsedFeatures: [FeatureSpec] = []
        for input in inputs {
            let tree = Parser.parse(source: input.interfaceSource)
            collectImports(from: tree, into: &imports)
            imports.insert(input.interfaceModule)
            collectNamedTypes(in: tree.statements, scope: [], into: &declarations)

            let stateName = "\(input.featureName)ViewState"
            let actionName = "\(input.featureName)ViewAction"
            let controllableName = "\(input.featureName)ViewControllable"

            guard case .struct(let stateDecl) = declarations[stateName] else {
                throw BridgeGenError.missingViewState(feature: input.featureName)
            }
            guard case .enum(let actionDecl) = declarations[actionName] else {
                throw BridgeGenError.missingViewAction(feature: input.featureName)
            }
            let stateSpec = try parseStruct(stateDecl, fullName: stateName)
            let actionSpec = try parseEnum(actionDecl, fullName: actionName)

            let hasChildSlots = findProtocol(named: controllableName, in: tree.statements)?
                .memberBlock.members.contains { $0.decl.is(FunctionDeclSyntax.self) } ?? false

            let resolvedFields = try stateSpec.fields.map { field in
                ValueField(
                    name: field.name,
                    type: try resolveType(
                        field.type,
                        scope: [stateName],
                        available: declarations,
                        typeMap: typeMap,
                        context: "\(input.featureName).\(field.name)"
                    )
                )
            }

            let resolvedActions = try actionSpec.cases.map { c in
                EnumCaseSpec(
                    name: c.name,
                    params: try c.params.map { p in
                        EnumParam(
                            label: p.label,
                            name: p.name,
                            type: try resolveType(
                                p.type,
                                scope: [actionName],
                                available: declarations,
                                typeMap: typeMap,
                                context: "\(input.featureName).\(c.name).\(p.name)"
                            )
                        )
                    }
                )
            }

            parsedFeatures.append(FeatureSpec(
                featureName: input.featureName,
                interfaceModule: input.interfaceModule,
                stateTypeName: stateName,
                actionTypeName: actionName,
                stateFields: resolvedFields,
                actions: resolvedActions,
                hasChildSlots: hasChildSlots
            ))
        }

        // Collect transitive dependencies from all feature stateFields and actions
        var usedTypes: [String: NamedTypeSpec] = [:]
        var orderedNames: [String] = []
        var visiting: Set<String> = []
        var usedMappings: [String: TypeMapping] = [:]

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
                let spec = try parse(declaration, fullName: fullName)
                visiting.insert(fullName)
                let scope = fullName.split(separator: ".").map(String.init)
                let resolvedSpec: NamedTypeSpec
                switch spec {
                case .struct(let s):
                    let fields = try s.fields.map { f -> ValueField in
                        let resolved = try resolveType(f.type, scope: scope, available: declarations, typeMap: typeMap, context: "\(fullName).\(f.name)")
                        try visitType(resolved, context: "\(fullName).\(f.name)")
                        return ValueField(name: f.name, type: resolved)
                    }
                    resolvedSpec = .struct(StructSpec(fullName: s.fullName, simpleName: s.simpleName, fields: fields))
                case .enum(let e):
                    let cases = try e.cases.map { c -> EnumCaseSpec in
                        let params = try c.params.map { p -> EnumParam in
                            let resolved = try resolveType(p.type, scope: scope, available: declarations, typeMap: typeMap, context: "\(fullName).\(c.name).\(p.name)")
                            try visitType(resolved, context: "\(fullName).\(c.name).\(p.name)")
                            return EnumParam(label: p.label, name: p.name, type: resolved)
                        }
                        return EnumCaseSpec(name: c.name, params: params, rawValue: c.rawValue)
                    }
                    resolvedSpec = .enum(EnumSpec(fullName: e.fullName, simpleName: e.simpleName, cases: cases, rawType: e.rawType))
                }
                visiting.remove(fullName)
                usedTypes[fullName] = resolvedSpec
                orderedNames.append(fullName)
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

        imports.remove("RIBs")
        return BridgeSchema(
            features: parsedFeatures,
            namedTypes: usedTypes,
            orderedTypeNames: orderedNames,
            importedModules: imports.sorted(),
            typeMappings: usedMappings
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

    private static func findProtocol(named name: String, in statements: CodeBlockItemListSyntax) -> ProtocolDeclSyntax? {
        for item in statements {
            if let proto = item.item.as(ProtocolDeclSyntax.self), proto.name.text == name {
                return proto
            }
        }
        return nil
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

    private static func parse(_ declaration: TypeDeclaration, fullName: String) throws -> NamedTypeSpec {
        switch declaration {
        case .struct(let decl): .struct(try parseStruct(decl, fullName: fullName))
        case .enum(let decl): .enum(try parseEnum(decl, fullName: fullName))
        }
    }

    private static func parseStruct(_ decl: StructDeclSyntax, fullName: String) throws -> StructSpec {
        StructSpec(fullName: fullName, simpleName: decl.name.text, fields: try parseStructFields(decl, context: fullName))
    }

    private static func parseEnum(_ decl: EnumDeclSyntax, fullName: String) throws -> EnumSpec {
        let rawType = rawType(of: decl)
        return EnumSpec(
            fullName: fullName,
            simpleName: decl.name.text,
            cases: try parseEnumCases(decl, rawType: rawType, context: fullName),
            rawType: rawType
        )
    }

    private static func parseStructFields(
        _ structDecl: StructDeclSyntax,
        context: String
    ) throws -> [ValueField] {
        var fields: [ValueField] = []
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
                let type = try parseSyntaxType(typeSyntax, context: "\(context).\(name)")
                fields.append(ValueField(name: name, type: type))
            }
        }
        return fields
    }

    private static func parseEnumCases(
        _ enumDecl: EnumDeclSyntax,
        rawType: RawValueType?,
        context: String
    ) throws -> [EnumCaseSpec] {
        var cases: [EnumCaseSpec] = []
        for member in enumDecl.memberBlock.members {
            guard let caseDecl = member.decl.as(EnumCaseDeclSyntax.self) else { continue }
            for element in caseDecl.elements {
                let caseName = element.name.text
                let raw = try rawType.map {
                    try rawValue(of: element, rawType: $0, previous: cases.last?.rawValue, context: "\(context).\(caseName)")
                }
                var params: [EnumParam] = []
                if let paramList = element.parameterClause?.parameters {
                    for (idx, param) in paramList.enumerated() {
                        let rawFirst = param.firstName?.text
                        let rawSecond = param.secondName?.text
                        let label: String? = (rawFirst == "_" || rawFirst == nil) ? nil : rawFirst
                        let paramName = rawSecond ?? (rawFirst == "_" ? nil : rawFirst) ?? (paramList.count == 1 ? "value" : "arg\(idx)")
                        let type = try parseSyntaxType(param.type, context: "\(context).\(caseName).\(paramName)")
                        params.append(EnumParam(label: label, name: paramName, type: type))
                    }
                }
                cases.append(EnumCaseSpec(name: caseName, params: params, rawValue: raw))
            }
        }
        return cases
    }

    private static func parseSyntaxType(_ typeSyntax: TypeSyntax, context: String) throws -> BridgeType {
        if let opt = typeSyntax.as(OptionalTypeSyntax.self) {
            return .optional(try parseSyntaxType(opt.wrappedType, context: context))
        }
        if let arr = typeSyntax.as(ArrayTypeSyntax.self) {
            return .array(try parseSyntaxType(arr.element, context: context))
        }
        if let dict = typeSyntax.as(DictionaryTypeSyntax.self) {
            return try parseDictionary(key: dict.key, value: dict.value, context: context)
        }
        if let ident = typeSyntax.as(IdentifierTypeSyntax.self) {
            let name = ident.name.text
            let genericArgs = ident.genericArgumentClause?.arguments.compactMap { $0.argument.as(TypeSyntax.self) } ?? []
            switch (name, genericArgs.count) {
            case ("Optional", 1): return .optional(try parseSyntaxType(genericArgs[0], context: context))
            case ("Array", 1): return .array(try parseSyntaxType(genericArgs[0], context: context))
            case ("Set", 1): return .set(try parseSyntaxType(genericArgs[0], context: context))
            case ("Dictionary", 2): return try parseDictionary(key: genericArgs[0], value: genericArgs[1], context: context)
            default: break
            }
            if let primitive = BridgePrimitive(rawValue: name) {
                return .primitive(primitive)
            }
            if ident.genericArgumentClause == nil {
                return .named(name)
            }
        }
        if let member = typeSyntax.as(MemberTypeSyntax.self) {
            return .named(member.trimmedDescription)
        }
        throw BridgeGenError.unsupportedType(context: context, typeName: typeSyntax.trimmedDescription)
    }

    /// 키는 기본 타입이나 이름 있는 타입(값 타입·`--type-map` 타입)만 된다. 컬렉션·Optional 키는 막는다.
    private static func parseDictionary(key: TypeSyntax, value: TypeSyntax, context: String) throws -> BridgeType {
        let keyType = try parseSyntaxType(key, context: context)
        switch keyType {
        case .primitive, .named, .mapped:
            return .dictionary(key: keyType, value: try parseSyntaxType(value, context: context))
        case .optional, .array, .set, .dictionary:
            throw BridgeGenError.unsupportedDictionaryKey(context: context, keyType: key.trimmedDescription)
        }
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

    private static func resolveType(
        _ type: BridgeType,
        scope: [String],
        available: [String: TypeDeclaration],
        typeMap: [String: TypeMapping],
        context: String
    ) throws -> BridgeType {
        func resolve(_ inner: BridgeType) throws -> BridgeType {
            try resolveType(inner, scope: scope, available: available, typeMap: typeMap, context: context)
        }
        switch type {
        case .primitive, .mapped:
            return type
        case .optional(let inner):
            return .optional(try resolve(inner))
        case .array(let inner):
            return .array(try resolve(inner))
        case .set(let inner):
            return .set(try resolve(inner))
        case .dictionary(let key, let value):
            return .dictionary(key: try resolve(key), value: try resolve(value))
        case .named(let rawName):
            // `--type-map`이 선언보다 우선한다. 계약 쪽 타입을 그대로 두고 wire 형태만 바꾸려는 것이다.
            if typeMap[rawName] != nil {
                return .mapped(rawName)
            }
            for end in stride(from: scope.count, through: 0, by: -1) {
                let candidate = (Array(scope.prefix(end)) + [rawName]).joined(separator: ".")
                if available[candidate] != nil {
                    return .named(candidate)
                }
            }
            throw BridgeGenError.unresolvedType(context: context, typeName: rawName)
        }
    }
}
