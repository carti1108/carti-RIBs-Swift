/// 호스트 쪽 앱 채널 디스패처(#44). Swift가 보낸 메시지를 `screenId`별로 피처 뷰에 나눠 주고,
/// 뷰가 낸 액션을 `action` 메시지로 돌려준다. 형식은 `docs/wire-format.md`를 따른다.
enum ChannelDispatcherGenerator {
    static func typeScript(schema: BridgeSchema) -> [String] {
        let names = schema.features.map(\.featureName)
        var lines: [String] = []
        lines.append("// 앱 채널(ADR-0037). Swift → 호스트 메시지.")
        lines.append("export type ChannelCoreMessage =")
        lines.append(#"  | { v: 1; op: "mount"; screenId: string; feature: ChannelFeatureName; parentId?: string | null; slot?: string | null }"#)
        lines.append(#"  | { v: 1; op: "render"; screenId: string; state: unknown }"#)
        lines.append(#"  | { v: 1; op: "unmount"; screenId: string }"#)
        lines.append(#"  | { v: 1; op: "request"; requestId: string; port: string; method: string; args: unknown };"#)
        lines.append("")
        lines.append("// 호스트 → Swift 메시지.")
        lines.append("export type ChannelHostMessage =")
        lines.append(#"  | { v: 1; op: "action"; screenId: string; action: unknown }"#)
        lines.append(#"  | { v: 1; op: "response"; requestId: string; result: unknown };"#)
        lines.append("")
        lines.append("export type ChannelFeatureName = \(names.map { "\"\($0)\"" }.joined(separator: " | "));")
        lines.append("")
        lines.append("/** 피처 뷰. `mount`부터 `unmount`까지 같은 `screenId`로 `render`가 온다. */")
        lines.append("export interface ChannelFeatureView<State, Action> {")
        lines.append("  mount(screenId: string, dispatch: (action: Action) => void): void;")
        lines.append("  render(screenId: string, state: State): void;")
        lines.append("  unmount(screenId: string): void;")
        lines.append("}")
        lines.append("")
        lines.append("export type ChannelFeatureViews = {")
        for feature in schema.features {
            lines.append("  \(feature.featureName): ChannelFeatureView<\(feature.stateTypeName), \(feature.actionTypeName)>;")
        }
        lines.append("};")
        lines.append("")
        lines.append(contentsOf: [
            "/**",
            " * Swift가 부르는 `send(message)`를 받아 피처 뷰에 나눠 준다. 데모처럼 일부 피처만 둘 수 있다.",
            " * `receive`는 액션 메시지를 Swift(`receiveChannelMessage`)로 넘긴다.",
            " */",
            "export function createChannelDispatcher(",
            "  views: Partial<ChannelFeatureViews>,",
            "  receive: (message: string) => void,",
            "  onError: (message: string, detail: unknown) => void = console.error,",
            "): { send(message: string): void } {",
            "  const features = new Map<string, ChannelFeatureName>();",
            "  // 피처마다 State·Action이 달라 여기서는 타입을 지운다. 값은 Swift 생성 코덱이 만든 것이다.",
            "  const view = (feature: ChannelFeatureName) => views[feature] as ChannelFeatureView<unknown, unknown> | undefined;",
            "  return {",
            "    send(text: string): void {",
            "      const message = JSON.parse(text) as ChannelCoreMessage;",
            "      if (message.v !== 1) return onError(\"RIBsChannel: unsupported version\", text);",
            "      switch (message.op) {",
            "        case \"mount\": {",
            "          const target = view(message.feature);",
            "          if (!target) return onError(`RIBsChannel: no view for ${message.feature}`, text);",
            "          const screenId = message.screenId;",
            "          features.set(screenId, message.feature);",
            "          target.mount(screenId, (action) => {",
            "            const reply: ChannelHostMessage = { v: 1, op: \"action\", screenId, action };",
            "            receive(JSON.stringify(reply));",
            "          });",
            "          return;",
            "        }",
            "        case \"render\": {",
            "          const feature = features.get(message.screenId);",
            "          if (feature) view(feature)?.render(message.screenId, message.state);",
            "          return;",
            "        }",
            "        case \"unmount\": {",
            "          const feature = features.get(message.screenId);",
            "          features.delete(message.screenId);",
            "          if (feature) view(feature)?.unmount(message.screenId);",
            "          return;",
            "        }",
            "        default:",
            "          return onError(\"RIBsChannel: unsupported message\", text);",
            "      }",
            "    },",
            "  };",
            "}",
            "",
        ])
        return lines
    }

    static func kotlin(schema: BridgeSchema) -> [String] {
        var lines: [String] = []
        lines.append("/** 피처 뷰(앱 채널, ADR-0037). `mount`부터 `unmount`까지 같은 `screenId`로 `render`가 온다. */")
        lines.append("interface ChannelFeatureView<State, Action> {")
        lines.append("    fun mount(screenId: String, dispatch: (Action) -> Unit)")
        lines.append("    fun render(screenId: String, state: State)")
        lines.append("    fun unmount(screenId: String)")
        lines.append("}")
        lines.append("")
        lines.append("/** 피처별 뷰. 데모처럼 일부 피처만 둘 수 있다. */")
        lines.append("class ChannelFeatureViews(")
        for (idx, feature) in schema.features.enumerated() {
            let comma = idx < schema.features.count - 1 ? "," : ""
            lines.append("    val \(lowerCamel(feature.featureName)): ChannelFeatureView<\(feature.stateTypeName), \(feature.actionTypeName)>? = null\(comma)")
        }
        lines.append(")")
        lines.append("")
        lines.append(contentsOf: [
            "/**",
            " * Swift가 보낸 메시지를 피처 뷰에 나눠 주고 액션을 `receive`로 돌려준다.",
            " * Swift는 메인 스레드에서 받으므로 `onMain`이 그 스레드로 넘긴다(Android는 메인 Looper).",
            " */",
            "class ChannelDispatcher(",
            "    private val views: ChannelFeatureViews,",
            "    private val receive: (String) -> Unit,",
            "    private val onMain: (() -> Unit) -> Unit = { it() },",
            ") {",
            "    private val features = HashMap<String, String>()",
            "",
            "    fun send(message: String) {",
            "        val json = JSONObject(message)",
            "        require(json.optInt(\"v\") == 1) { \"Unsupported channel message version: $message\" }",
            "        val screenId = json.getString(\"screenId\")",
            "        when (val op = json.getString(\"op\")) {",
            "            \"mount\" -> mount(screenId, json.getString(\"feature\"))",
            "            \"render\" -> render(screenId, json.getJSONObject(\"state\"))",
            "            \"unmount\" -> unmount(screenId)",
            "            else -> error(\"Unsupported channel op '$op': $message\")",
            "        }",
            "    }",
            "",
            "    private fun dispatch(screenId: String, action: JSONObject) {",
            "        val message = JSONObject().put(\"v\", 1).put(\"op\", \"action\").put(\"screenId\", screenId).put(\"action\", action)",
            "        onMain { receive(message.toString()) }",
            "    }",
            "",
            "    private fun mount(screenId: String, feature: String) {",
            "        features[screenId] = feature",
            "        when (feature) {",
        ])
        for feature in schema.features {
            lines.append("            \"\(feature.featureName)\" -> views.\(lowerCamel(feature.featureName))?.mount(screenId) { dispatch(screenId, it.toJson()) }")
        }
        lines.append(contentsOf: [
            "            else -> error(\"Unknown channel feature: $feature\")",
            "        }",
            "    }",
            "",
            "    private fun render(screenId: String, state: JSONObject) {",
            "        when (features[screenId]) {",
        ])
        for feature in schema.features {
            lines.append("            \"\(feature.featureName)\" -> views.\(lowerCamel(feature.featureName))?.render(screenId, \(feature.stateTypeName).fromJson(state))")
        }
        lines.append(contentsOf: [
            "            else -> Unit",
            "        }",
            "    }",
            "",
            "    private fun unmount(screenId: String) {",
            "        when (features.remove(screenId)) {",
        ])
        for feature in schema.features {
            lines.append("            \"\(feature.featureName)\" -> views.\(lowerCamel(feature.featureName))?.unmount(screenId)")
        }
        lines.append(contentsOf: [
            "            else -> Unit",
            "        }",
            "    }",
            "}",
            "",
        ])
        return lines
    }

    private static func lowerCamel(_ name: String) -> String {
        guard let first = name.first else { return name }
        return first.lowercased() + name.dropFirst()
    }
}
