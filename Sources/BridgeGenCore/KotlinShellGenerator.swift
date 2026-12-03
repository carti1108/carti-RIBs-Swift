/// 셸 기능마다 Kotlin 처리 인터페이스(`<Protocol>Shell`)를 만든다(#45, ADR-0043).
/// 코루틴 없이 결과를 `reply`로 돌려준다. 어느 스레드에서 불러도 스토어가 `onMain`으로 넘긴다.
enum KotlinShellGenerator {
    static func lines(schema: BridgeSchema) -> [String] {
        var lines = [
            "/** 셸 기능 결과(ADR-0043). 반환 타입이 없으면 `Success(Unit)`이다. */",
            "sealed interface ShellResult<out T, out E> {",
            "    data class Success<T>(val value: T) : ShellResult<T, Nothing>",
            "    data class Failure<E>(val error: E) : ShellResult<Nothing, E>",
            "    data class Transport(val message: String) : ShellResult<Nothing, Nothing>",
            "}",
            "",
        ]
        for capability in schema.shellCapabilities {
            lines.append("interface \(capability.name)Shell {")
            for method in capability.methods {
                let params = method.params.map { "\($0.name): \(KotlinGenerator.ktType($0.type, schema: schema))" }
                let value = method.returnType.map { KotlinGenerator.ktType($0, schema: schema) } ?? "Unit"
                let error = KotlinGenerator.ktTypeName(for: method.errorType)
                let reply = "reply: (ShellResult<\(value), \(error)>) -> Unit"
                lines.append("    fun \(method.name)(\((params + [reply]).joined(separator: ", ")))")
            }
            lines.append("}")
            lines.append("")
        }
        lines.append("/** 셸이 구현한 셸 기능. 빠진 셸 기능의 요청에는 `transport`로 답한다. */")
        if schema.shellCapabilities.isEmpty {
            lines.append("class ChannelShell")
        } else {
            lines.append("class ChannelShell(")
            for capability in schema.shellCapabilities {
                lines.append("    val \(propertyName(capability)): \(capability.name)Shell? = null,")
            }
            lines.append(")")
        }
        lines.append("")
        return lines
    }

    /// `ChannelStore` 안에 들어가는 `callShell`. 처리할 곳이 없으면 false다. 인자를 읽지 못하면 예외를 던진다.
    static func storeLines(schema: BridgeSchema) -> [String] {
        var lines = ["    private fun callShell(port: String, method: String, args: JSONObject, reply: (JSONObject) -> Unit): Boolean {"]
        if !schema.shellCapabilities.isEmpty {
            lines.append("        when (port) {")
            for capability in schema.shellCapabilities {
                lines.append("            \"\(capability.name)\" -> {")
                lines.append("                val handler = shell.\(propertyName(capability)) ?: return false")
                lines.append("                when (method) {")
                for method in capability.methods {
                    lines.append("                    \"\(method.name)\" -> \(callLine(method, schema: schema))")
                }
                lines.append("                    else -> return false")
                lines.append("                }")
                lines.append("            }")
                lines.append("            else -> return false")
            }
            lines.append("        }")
            lines.append("        return true")
        } else {
            lines.append("        return false")
        }
        lines.append("    }")
        lines.append("")
        for errorType in errorTypes(schema) {
            guard case .enum(let spec)? = schema.namedTypes[errorType] else { continue }
            let name = KotlinGenerator.ktTypeName(for: errorType)
            guard spec.isSimple else { continue }
            // 단순 enum도 `failure.error`에서는 `{"kind": case 이름}` 객체다.
            lines.append("    private fun shellErrorJson(error: \(name)): JSONObject = when (error) {")
            for c in spec.cases {
                lines.append("        \(name).\(KotlinGenerator.pascalCase(c.name)) -> JSONObject().put(\"kind\", \"\(c.name)\")")
            }
            lines.append("    }")
            lines.append("")
        }
        return lines
    }

    private static func callLine(_ method: ShellMethodSpec, schema: BridgeSchema) -> String {
        let args = method.params.map {
            KotlinGenerator.decodeExpr("args.opt(\"\($0.name)\")", type: $0.type, schema: schema, depth: 0)
        }
        let value = method.returnType.map { "{ v -> \(KotlinGenerator.encodeExpr("v", type: $0, schema: schema, depth: 1)) }" } ?? "{ null }"
        let error: String
        if case .enum(let spec)? = schema.namedTypes[method.errorType], spec.isSimple {
            error = "{ e -> shellErrorJson(e) }"
        } else {
            error = "{ e -> e.toJson() }"
        }
        let call = args.isEmpty ? "handler.\(method.name)" : "handler.\(method.name)(\(args.joined(separator: ", ")))"
        return "\(call) { reply(shellResultJson(it, \(value), \(error))) }"
    }

    private static func errorTypes(_ schema: BridgeSchema) -> [String] {
        var seen: Set<String> = []
        return schema.shellCapabilities.flatMap(\.methods).map(\.errorType).filter { seen.insert($0).inserted }
    }

    /// 앞의 대문자 묶음을 소문자로 바꾼다. 다음 낱말의 첫 글자는 남긴다(`HTTPTransport` → `httpTransport`).
    static func propertyName(_ capability: ShellCapabilitySpec) -> String {
        let chars = Array(capability.name)
        var upper = 0
        while upper < chars.count, chars[upper].isUppercase { upper += 1 }
        let lowered = upper > 1 && upper < chars.count ? upper - 1 : upper
        return String(chars[..<lowered]).lowercased() + String(chars[lowered...])
    }
}
