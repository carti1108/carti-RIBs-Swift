/// 셸 기능 프로토콜마다 채널 프록시(`<Protocol>ChannelProxy`)를 만든다(#45, ADR-0043).
///
/// 프록시는 `call(port, method, args)`(보통 `channel.call`)로 `request`를 보내고 결과를 프로토콜의 반환 값이나 오류로 바꾼다.
/// 셸이 보낸 오류는 늘 `{"kind": …}` 객체라, 오류 enum마다 그 꼴의 디코더(`decodeShellFailure<Error>`)를 따로 만든다.
enum SwiftShellGenerator {
    static let imports = [
        "import enum RIBsChannel.ShellCallResult",
        "import protocol RIBsChannel.ShellCallError",
    ]

    static func lines(schema: BridgeSchema) -> [String] {
        guard !schema.shellCapabilities.isEmpty else { return [] }
        var lines = [runtimeShellHelpers, ""]
        for errorType in errorTypes(schema) {
            guard case .enum(let spec)? = schema.namedTypes[errorType] else { continue }
            let swiftType = SwiftChannelGenerator.swiftTypeName(.named(errorType), schema: schema)
            let fnName = "decodeShellFailure\(SwiftChannelGenerator.swiftFuncSuffix(for: errorType))"
            lines.append(contentsOf: SwiftChannelGenerator.enumDecoderLines(fnName: fnName, swiftType: swiftType, spec: spec, schema: schema, access: "private", forceTaggedObject: true))
            lines.append("")
        }
        for capability in schema.shellCapabilities {
            lines.append(contentsOf: proxy(capability, schema: schema))
            lines.append("")
        }
        return lines
    }

    /// 오류 enum 이름. 처음 쓰인 순서다.
    private static func errorTypes(_ schema: BridgeSchema) -> [String] {
        var seen: Set<String> = []
        return schema.shellCapabilities.flatMap(\.methods).map(\.errorType).filter { seen.insert($0).inserted }
    }

    private static func proxy(_ capability: ShellCapabilitySpec, schema: BridgeSchema) -> [String] {
        var lines: [String] = []
        lines.append("/// `\(capability.name)`을 채널의 `request`·`response`로 부른다. `call`에는 보통 `channel.call`을 넘긴다.")
        lines.append("@MainActor")
        lines.append("final class \(capability.name)ChannelProxy: \(capability.name) {")
        lines.append("    private let call: @MainActor (_ port: String, _ method: String, _ args: JSONValue) async -> ShellCallResult")
        lines.append("")
        lines.append("    init(call: @escaping @MainActor (_ port: String, _ method: String, _ args: JSONValue) async -> ShellCallResult) {")
        lines.append("        self.call = call")
        lines.append("    }")
        for method in capability.methods {
            lines.append("")
            lines.append(contentsOf: methodLines(method, port: capability.name, schema: schema).map { "    " + $0 })
        }
        lines.append("}")
        return lines
    }

    private static func methodLines(_ method: ShellMethodSpec, port: String, schema: BridgeSchema) -> [String] {
        let errorType = SwiftChannelGenerator.swiftTypeName(.named(method.errorType), schema: schema)
        let decodeError = "decodeShellFailure\(SwiftChannelGenerator.swiftFuncSuffix(for: method.errorType))"
        let params = method.params.map { p -> String in
            let type = SwiftChannelGenerator.swiftTypeName(p.type, schema: schema)
            switch p.label {
            case nil: return "_ \(p.name): \(type)"
            case p.name: return "\(p.name): \(type)"
            case let label?: return "\(label) \(p.name): \(type)"
            }
        }.joined(separator: ", ")
        let returns = method.returnType.map { " -> \(SwiftChannelGenerator.swiftTypeName($0, schema: schema))" } ?? ""
        let args = method.params.isEmpty
            ? ".object([:])"
            : ".object([\(method.params.map { "\"\($0.name)\": \(SwiftChannelGenerator.swiftEncodeExpr($0.name, type: $0.type, schema: schema))" }.joined(separator: ", "))])"
        var lines = ["func \(method.name)(\(params)) async throws(\(errorType))\(returns) {"]
        lines.append("    let result = await call(\"\(port)\", \"\(method.name)\", \(args))")
        guard let returnType = method.returnType else {
            lines.append("    _ = try bridgeShellValue(result, decodeError: \(decodeError))")
            lines.append("}")
            return lines
        }
        lines.append("    let value = try bridgeShellValue(result, decodeError: \(decodeError))")
        lines.append("    do {")
        lines.append("        return \(SwiftChannelGenerator.swiftDecodeValue("value", type: returnType, schema: schema))")
        lines.append("    } catch {")
        lines.append("        throw .transport(\"undecodable shell result: \\(error)\")")
        lines.append("    }")
        lines.append("}")
        return lines
    }
}

private let runtimeShellHelpers = #"""
/// 셸 기능 결과에서 성공 값을 꺼낸다. 반환 타입이 없으면 `.null`이다. 실패·전송 오류·취소는 오류 타입 `E`로 던진다.
fileprivate func bridgeShellValue<E: ShellCallError>(
    _ result: ShellCallResult,
    decodeError: (JSONValue) throws -> E
) throws(E) -> JSONValue {
    switch result {
    case .success(let value):
        return value ?? .null
    case .failure(let error):
        let decoded: E
        do {
            decoded = try decodeError(error)
        } catch {
            throw E.transport("undecodable shell error: \(error)")
        }
        throw decoded
    case .transport(let message):
        throw E.transport(message)
    case .cancelled:
        throw E.cancelled
    }
}
"""#
