/// 셸 기능마다 TS 처리 인터페이스(`<Protocol>Shell`)를 만든다(#45, ADR-0043). 셸은 이것만 구현해 스토어에 넘긴다.
/// 인자와 결과는 wire 값 그대로다. 오류는 늘 `{"kind": …}` 객체라, 문자열·숫자로 나가는 단순 enum만 그 꼴의 타입(`<Error>Failure`)을 따로 둔다.
enum TypeScriptShellGenerator {
    static func lines(schema: BridgeSchema) -> [String] {
        var lines: [String] = []
        lines.append("/** 셸 기능 결과(ADR-0040 결정 6). 반환 타입이 없으면 `{ kind: \"success\" }`로 `value`를 뺀다. */")
        lines.append("export type ShellResult<T, E> =")
        lines.append("  | ([T] extends [void] ? { kind: \"success\"; value?: undefined } : { kind: \"success\"; value: T })")
        lines.append("  | { kind: \"failure\"; error: E }")
        lines.append("  | { kind: \"transport\"; message: string };")
        lines.append("")
        var seen: Set<String> = []
        for method in schema.shellCapabilities.flatMap(\.methods) where seen.insert(method.errorType).inserted {
            guard case .enum(let spec)? = schema.namedTypes[method.errorType], spec.isSimple else { continue }
            lines.append("export type \(failureName(method.errorType, schema: schema)) =")
            for c in spec.cases {
                lines.append("  | \(TypeScriptGenerator.tsCaseUnion(c, schema: schema))")
            }
            lines[lines.count - 1] += ";"
            lines.append("")
        }
        for capability in schema.shellCapabilities {
            lines.append("export interface \(capability.name)Shell {")
            for method in capability.methods {
                let params = method.params.map { "\($0.name): \(TypeScriptGenerator.tsType($0.type, schema: schema))" }.joined(separator: ", ")
                let value = method.returnType.map { TypeScriptGenerator.tsType($0, schema: schema) } ?? "void"
                lines.append("  \(method.name)(\(params)): Promise<ShellResult<\(value), \(failureName(method.errorType, schema: schema))>>;")
            }
            lines.append("}")
            lines.append("")
        }
        lines.append("/** 셸이 구현한 셸 기능. 빠진 셸 기능의 요청에는 `transport`로 답한다. */")
        if schema.shellCapabilities.isEmpty {
            lines.append("export type ChannelShell = Record<string, never>;")
        } else {
            lines.append("export type ChannelShell = {")
            for capability in schema.shellCapabilities {
                lines.append("  \(capability.name)?: \(capability.name)Shell;")
            }
            lines.append("};")
        }
        lines.append("")
        lines.append("/** `request` 하나를 셸 기능 메서드에 넘긴다. 처리할 곳이 없으면 undefined다. */")
        lines.append("function callShell(shell: ChannelShell, port: string, method: string, args: Record<string, any>): Promise<ShellResult<unknown, unknown>> | undefined {")
        if !schema.shellCapabilities.isEmpty {
            lines.append("  switch (port) {")
            for capability in schema.shellCapabilities {
                lines.append("    case \"\(capability.name)\": {")
                lines.append("      const handler = shell.\(capability.name);")
                lines.append("      if (!handler) return undefined;")
                lines.append("      switch (method) {")
                for method in capability.methods {
                    let args = method.params.map { "args.\($0.name)" }.joined(separator: ", ")
                    lines.append("        case \"\(method.name)\": return handler.\(method.name)(\(args)) as Promise<ShellResult<unknown, unknown>>;")
                }
                lines.append("      }")
                lines.append("      return undefined;")
                lines.append("    }")
            }
            lines.append("  }")
        }
        lines.append("  return undefined;")
        lines.append("}")
        lines.append("")
        return lines
    }

    /// `failure.error`의 TS 타입. 단순 enum이 아니면 생성된 enum 타입이 이미 `{kind}` 객체다.
    static func failureName(_ errorType: String, schema: BridgeSchema) -> String {
        let name = TypeScriptGenerator.tsTypeName(for: errorType)
        guard case .enum(let spec)? = schema.namedTypes[errorType], spec.isSimple else { return name }
        return "\(name)Failure"
    }
}
