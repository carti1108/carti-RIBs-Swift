import SwiftSyntax

/// `ShellProvided`를 따르는 프로토콜을 셸 기능으로 읽는다(#45, ADR-0043).
extension ContractParser {
    static let shellMarker = "ShellProvided"

    /// 파일 맨 위에 선언한 셸 기능 프로토콜.
    static func shellProtocols(in tree: SourceFileSyntax) -> [ProtocolDeclSyntax] {
        tree.statements.compactMap { item in
            guard let decl = item.item.as(ProtocolDeclSyntax.self),
                  decl.inheritanceClause?.inheritedTypes.contains(where: { $0.type.trimmedDescription == shellMarker }) == true
            else { return nil }
            return decl
        }
    }

    /// 메서드의 타입을 해석한다. 오류 타입이 enum인지는 이름 있는 타입을 모두 모은 뒤 `checkShellErrors`가 본다.
    static func parseShellCapability(_ decl: ProtocolDeclSyntax, resolver: inout TypeResolver) throws -> ShellCapabilitySpec {
        let name = decl.name.text
        func invalid(_ reason: String) -> BridgeGenError {
            .invalidShellCapability(name: name, reason: reason)
        }
        var methods: [ShellMethodSpec] = []
        for member in decl.memberBlock.members {
            guard let function = member.decl.as(FunctionDeclSyntax.self) else { continue }
            let method = function.name.text
            let signature = function.signature
            guard signature.effectSpecifiers?.asyncSpecifier != nil else {
                throw invalid("'\(method)'이 async가 아닙니다.")
            }
            guard let errorSyntax = signature.effectSpecifiers?.throwsClause?.type else {
                throw invalid("'\(method)'이 오류 타입을 정한 throws(E)가 아닙니다.")
            }
            func resolve(_ syntax: TypeSyntax, _ context: String) throws -> BridgeType {
                try resolver.resolve(syntax, in: ResolveContext(scope: [name], shapeContext: "\(name).\(method).\(context)", nameContext: "\(name).\(method).\(context)"))
            }
            guard case .named(let errorType) = try resolve(errorSyntax, "error") else {
                throw invalid("'\(method)'의 오류 타입 '\(errorSyntax.trimmedDescription)'이 enum이 아닙니다.")
            }
            let params = try signature.parameterClause.parameters.map { param in
                let first = param.firstName.text
                let paramName = param.secondName?.text ?? first
                return EnumParam(label: first == "_" ? nil : first, name: paramName, type: try resolve(param.type, paramName))
            }
            let returnType = try signature.returnClause.map { try resolve($0.type, "return") }
            methods.append(ShellMethodSpec(name: method, params: params, returnType: returnType, errorType: errorType))
        }
        return ShellCapabilitySpec(name: name, methods: methods)
    }

    /// 오류 타입은 `failure.error`에서 늘 `{"kind": …}` 객체로 나가므로 enum이어야 한다.
    static func checkShellErrors(_ capabilities: [ShellCapabilitySpec], namedTypes: [String: NamedTypeSpec]) throws {
        for capability in capabilities {
            for method in capability.methods {
                guard case .enum? = namedTypes[method.errorType] else {
                    throw BridgeGenError.invalidShellCapability(
                        name: capability.name,
                        reason: "'\(method.name)'의 오류 타입 '\(method.errorType)'이 enum이 아닙니다."
                    )
                }
            }
        }
    }
}
