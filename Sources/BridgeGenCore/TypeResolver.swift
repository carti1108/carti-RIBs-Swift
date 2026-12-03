import SwiftSyntax

/// 모델 소스에서 모은 타입 선언. 파싱은 화면 계약이 닿을 때 한다.
enum TypeDeclaration {
    case `struct`(StructDeclSyntax)
    case `enum`(EnumDeclSyntax)

    /// 제네릭 매개변수 이름. 제네릭이 아니면 빈 배열이다.
    var genericParameterNames: [String] {
        let clause: GenericParameterClauseSyntax?
        switch self {
        case .struct(let decl): clause = decl.genericParameterClause
        case .enum(let decl): clause = decl.genericParameterClause
        }
        return clause?.parameters.map(\.name.text) ?? []
    }
}

/// 타입 하나를 해석하는 자리.
struct ResolveContext {
    /// 이름을 찾을 때 안쪽부터 거슬러 올라갈 선언 경로(예: `["Outer", "Inner"]`).
    let scope: [String]
    /// 제네릭 매개변수 이름 → 이미 해석한 타입 인자.
    let substitutions: [String: BridgeType]
    /// 경계를 건널 수 없는 모양(튜플·클로저·컬렉션 키)을 알릴 때 쓰는 위치.
    let shapeContext: String
    /// 이름을 찾지 못하거나 제네릭 인자가 맞지 않을 때 쓰는 위치.
    let nameContext: String

    init(scope: [String], substitutions: [String: BridgeType] = [:], shapeContext: String, nameContext: String) {
        self.scope = scope
        self.substitutions = substitutions
        self.shapeContext = shapeContext
        self.nameContext = nameContext
    }

    /// 이름 있는 타입 안의 필드·연관값은 두 위치가 같다.
    init(scope: [String], substitutions: [String: BridgeType], context: String) {
        self.init(scope: scope, substitutions: substitutions, shapeContext: context, nameContext: context)
    }
}

/// 소스의 타입 표기를 `BridgeType`으로 바꾼다. 제네릭 타입은 계약 전체에서 타입 인자 조합 하나만 받는다(ADR-0040).
struct TypeResolver {
    let declarations: [String: TypeDeclaration]
    let typeMap: [String: TypeMapping]
    /// 제네릭 타입 전체 이름 → 처음 쓰인 타입 인자.
    private(set) var specializations: [String: [BridgeType]] = [:]

    init(declarations: [String: TypeDeclaration], typeMap: [String: TypeMapping]) {
        self.declarations = declarations
        self.typeMap = typeMap
    }

    mutating func resolve(_ syntax: TypeSyntax, in context: ResolveContext) throws -> BridgeType {
        if let opt = syntax.as(OptionalTypeSyntax.self) {
            return .optional(try resolve(opt.wrappedType, in: context))
        }
        if let arr = syntax.as(ArrayTypeSyntax.self) {
            return .array(try resolve(arr.element, in: context))
        }
        if let dict = syntax.as(DictionaryTypeSyntax.self) {
            return try resolveDictionary(key: dict.key, value: dict.value, in: context)
        }
        if let ident = syntax.as(IdentifierTypeSyntax.self) {
            return try resolveIdentifier(ident, in: context)
        }
        if let member = syntax.as(MemberTypeSyntax.self) {
            let rawName = "\(member.baseType.trimmedDescription).\(member.name.text)"
            return try resolveNamed(rawName, arguments: Self.arguments(of: member.genericArgumentClause), in: context)
        }
        throw BridgeGenError.unsupportedType(context: context.shapeContext, typeName: syntax.trimmedDescription)
    }

    private mutating func resolveIdentifier(_ ident: IdentifierTypeSyntax, in context: ResolveContext) throws -> BridgeType {
        let name = ident.name.text
        let arguments = Self.arguments(of: ident.genericArgumentClause)
        switch (name, arguments.count) {
        case ("Optional", 1): return .optional(try resolve(arguments[0], in: context))
        case ("Array", 1): return .array(try resolve(arguments[0], in: context))
        case ("Set", 1): return .set(try resolve(arguments[0], in: context))
        case ("Dictionary", 2): return try resolveDictionary(key: arguments[0], value: arguments[1], in: context)
        default: break
        }
        if arguments.isEmpty {
            if let substituted = context.substitutions[name] { return substituted }
            if let primitive = BridgePrimitive(rawValue: name) { return .primitive(primitive) }
        }
        return try resolveNamed(name, arguments: arguments, in: context)
    }

    /// 키는 기본 타입이나 이름 있는 타입(값 타입·`--type-map` 타입)만 된다. 컬렉션·Optional 키는 막는다.
    private mutating func resolveDictionary(key: TypeSyntax, value: TypeSyntax, in context: ResolveContext) throws -> BridgeType {
        let keyType = try resolve(key, in: context)
        switch keyType {
        case .primitive, .named, .mapped:
            return .dictionary(key: keyType, value: try resolve(value, in: context))
        case .optional, .array, .set, .dictionary:
            throw BridgeGenError.unsupportedDictionaryKey(context: context.shapeContext, keyType: key.trimmedDescription)
        }
    }

    private mutating func resolveNamed(_ rawName: String, arguments: [TypeSyntax], in context: ResolveContext) throws -> BridgeType {
        // `--type-map`이 선언보다 우선한다. 계약 쪽 타입을 그대로 두고 wire 형태만 바꾸려는 것이다.
        if typeMap[rawName] != nil, arguments.isEmpty {
            return .mapped(rawName)
        }
        guard let fullName = lookUp(rawName, scope: context.scope), let declaration = declarations[fullName] else {
            if arguments.isEmpty {
                throw BridgeGenError.unresolvedType(context: context.nameContext, typeName: rawName)
            }
            throw BridgeGenError.unsupportedType(context: context.shapeContext, typeName: "\(rawName)<\(arguments.map(\.trimmedDescription).joined(separator: ", "))>")
        }
        let parameters = declaration.genericParameterNames
        guard parameters.count == arguments.count else {
            throw BridgeGenError.genericArgumentCount(
                context: context.nameContext, typeName: fullName, expected: parameters.count, actual: arguments.count
            )
        }
        if arguments.isEmpty { return .named(fullName) }

        let resolved = try arguments.map { try resolve($0, in: context) }
        if let first = specializations[fullName], first != resolved {
            throw BridgeGenError.conflictingGenericArguments(
                context: context.nameContext,
                typeName: fullName,
                first: spelling(fullName, arguments: first),
                second: spelling(fullName, arguments: resolved)
            )
        }
        specializations[fullName] = resolved
        return .named(fullName)
    }

    private func lookUp(_ rawName: String, scope: [String]) -> String? {
        for end in stride(from: scope.count, through: 0, by: -1) {
            let candidate = (Array(scope.prefix(end)) + [rawName]).joined(separator: ".")
            if declarations[candidate] != nil { return candidate }
        }
        return nil
    }

    private func spelling(_ fullName: String, arguments: [BridgeType]) -> String {
        let names = arguments.map { SwiftChannelGenerator.swiftTypeName($0) { specializations[$0] ?? [] } }
        return "\(fullName)<\(names.joined(separator: ", "))>"
    }

    private static func arguments(of clause: GenericArgumentClauseSyntax?) -> [TypeSyntax] {
        clause?.arguments.compactMap { $0.argument.as(TypeSyntax.self) } ?? []
    }
}

extension TypeResolver {
    /// 앞 피처에서 정한 특수화를 이어받는다. 피처가 달라도 생성물 이름은 하나라 충돌을 같은 표에서 본다.
    mutating func adopt(_ specializations: [String: [BridgeType]]) {
        self.specializations.merge(specializations) { first, _ in first }
    }
}
