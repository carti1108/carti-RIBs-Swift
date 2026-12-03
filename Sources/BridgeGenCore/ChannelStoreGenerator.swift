/// 셸 쪽 앱 채널 스토어(#46, ADR-0041). Swift가 보낸 메시지로 화면 id 트리와 화면별 상태를 들고 있고,
/// 부모 화면에는 슬롯별 자식 `screenId`를 준다. 셸은 이 트리를 그리기만 한다. 형식은 `docs/wire-format.md`를 따른다.
enum ChannelStoreGenerator {
    static func typeScript(schema: BridgeSchema) -> [String] {
        let names = schema.features.map(\.featureName)
        var lines: [String] = []
        lines.append("// 앱 채널(ADR-0037). Swift → 셸 메시지.")
        lines.append("export type ChannelCoreMessage =")
        lines.append(#"  | { v: 1; op: "mount"; screenId: string; feature: ChannelFeatureName; parentId?: string | null; slot?: string | null }"#)
        lines.append(#"  | { v: 1; op: "render"; screenId: string; state: unknown }"#)
        lines.append(#"  | { v: 1; op: "unmount"; screenId: string }"#)
        lines.append(#"  | { v: 1; op: "request"; requestId: string; port: string; method: string; args: unknown };"#)
        lines.append("")
        lines.append("// 셸 → Swift 메시지.")
        lines.append("export type ChannelHostMessage =")
        lines.append(#"  | { v: 1; op: "action"; screenId: string; action: unknown }"#)
        lines.append(#"  | { v: 1; op: "response"; requestId: string; result: unknown };"#)
        lines.append("")
        lines.append("export type ChannelFeatureName = \(names.map { "\"\($0)\"" }.joined(separator: " | "));")
        lines.append("")
        lines.append("// 피처별 자식 슬롯. 값은 그 슬롯에 올라간 자식 화면의 screenId다.")
        for feature in schema.features {
            if feature.slots.isEmpty {
                lines.append("export type \(feature.featureName)Slots = Record<string, never>;")
            } else {
                let fields = feature.slots.map { "\($0)?: string" }.joined(separator: "; ")
                lines.append("export type \(feature.featureName)Slots = { \(fields) };")
            }
        }
        lines.append("")
        lines.append("/** 채널 화면 하나. `state`는 첫 `render` 전까지 null이다. 바뀔 때마다 새 객체다. */")
        lines.append("export type ChannelScreen =")
        for (idx, feature) in schema.features.enumerated() {
            let end = idx == schema.features.count - 1 ? ";" : ""
            lines.append(
                "  | { readonly screenId: string; readonly feature: \"\(feature.featureName)\"; "
                    + "readonly state: \(feature.stateTypeName) | null; readonly slots: \(feature.featureName)Slots; "
                    + "readonly dispatch: (action: \(feature.actionTypeName)) => void }\(end)"
            )
        }
        lines.append("")
        lines.append("const channelSlots: Record<ChannelFeatureName, readonly string[]> = {")
        for feature in schema.features {
            lines.append("  \(feature.featureName): [\(feature.slots.map { "\"\($0)\"" }.joined(separator: ", "))],")
        }
        lines.append("};")
        lines.append("")
        lines.append(contentsOf: typeScriptStore)
        return lines
    }

    private static let typeScriptStore: [String] = [
        "export interface ChannelStore {",
        "  /** Swift가 부르는 `send(message)`. */",
        "  send(message: string): void;",
        "  /** 부모 없이 올라간 화면 id. 올라간 순서다. */",
        "  roots(): readonly string[];",
        "  screen(screenId: string): ChannelScreen | undefined;",
        "  /** 메시지 하나를 반영할 때마다 부른다. 바뀐 화면만 새 객체가 되므로 참조 비교로 다시 그릴지 정할 수 있다. */",
        "  subscribe(listener: () => void): () => void;",
        "}",
        "",
        "/**",
        " * 화면 id 트리를 들고 있는 스토어를 만든다. 화면의 `dispatch`는 액션 메시지를 `receive`(Swift `receiveChannelMessage`)로 넘긴다.",
        " * 형식이 틀린 메시지는 반영하지 않고 `onError`로 알린다.",
        " * `request`는 `shell`의 셸 기능에 넘기고 결과를 `response`로 돌려준다. 처리할 곳이 없거나 처리 중 예외가 나면 `transport`로 답한다(ADR-0043).",
        " */",
        "export function createChannelStore(",
        "  receive: (message: string) => void,",
        "  onError: (message: string, detail: unknown) => void = console.error,",
        "  shell: ChannelShell = {},",
        "): ChannelStore {",
        "  const screens = new Map<string, ChannelScreen>();",
        "  const places = new Map<string, { parentId: string; slot: string }>();",
        "  const listeners = new Set<() => void>();",
        "  let roots: readonly string[] = [];",
        "",
        "  const slotOf = (screen: ChannelScreen, slot: string) => (screen.slots as Record<string, string | undefined>)[slot];",
        "  const setSlot = (parentId: string, slot: string, child: string | undefined) => {",
        "    const parent = screens.get(parentId);",
        "    if (!parent) return;",
        "    const slots: Record<string, string | undefined> = { ...parent.slots };",
        "    if (child === undefined) delete slots[slot];",
        "    else slots[slot] = child;",
        "    screens.set(parentId, { ...parent, slots } as ChannelScreen);",
        "  };",
        "  // 자식부터 지운다. Swift도 자식을 먼저 내리지만, 부모만 내려와도 트리가 남지 않게 한다.",
        "  const remove = (screenId: string): void => {",
        "    for (const [child, place] of [...places]) if (place.parentId === screenId) remove(child);",
        "    const place = places.get(screenId);",
        "    places.delete(screenId);",
        "    if (!place) roots = roots.filter((id) => id !== screenId);",
        "    else {",
        "      const parent = screens.get(place.parentId);",
        "      if (parent && slotOf(parent, place.slot) === screenId) setSlot(place.parentId, place.slot, undefined);",
        "    }",
        "    screens.delete(screenId);",
        "  };",
        "",
        "  const reply = (requestId: string, result: ShellResult<unknown, unknown>) => {",
        "    const response: ChannelHostMessage = { v: 1, op: \"response\", requestId, result };",
        "    receive(JSON.stringify(response));",
        "  };",
        "  const handleRequest = (requestId: string, port: string, method: string, args: unknown) => {",
        "    const transport = (detail: unknown) => reply(requestId, { kind: \"transport\", message: String(detail) });",
        "    let pending: Promise<ShellResult<unknown, unknown>> | undefined;",
        "    try {",
        "      pending = callShell(shell, port, method, (args ?? {}) as Record<string, any>);",
        "    } catch (error) {",
        "      return transport(error);",
        "    }",
        "    if (!pending) return transport(`RIBsChannel: no shell handler for ${port}.${method}`);",
        "    pending.then((result) => reply(requestId, result), transport);",
        "  };",
        "",
        "  return {",
        "    send(text: string): void {",
        "      const message = JSON.parse(text) as ChannelCoreMessage;",
        "      if (message.v !== 1) return onError(\"RIBsChannel: unsupported version\", text);",
        "      switch (message.op) {",
        "        case \"mount\": {",
        "          const { screenId, feature } = message;",
        "          if (!(feature in channelSlots)) return onError(`RIBsChannel: unknown feature ${feature}`, text);",
        "          const parentId = message.parentId ?? null;",
        "          const slot = message.slot ?? null;",
        "          const parent = parentId === null ? undefined : screens.get(parentId);",
        "          if (parentId !== null && (!parent || slot === null || !channelSlots[parent.feature].includes(slot))) {",
        "            return onError(`RIBsChannel: no slot ${slot} in ${parentId}`, text);",
        "          }",
        "          if (screens.has(screenId)) remove(screenId);",
        "          const dispatch = (action: unknown) => {",
        "            const reply: ChannelHostMessage = { v: 1, op: \"action\", screenId, action };",
        "            receive(JSON.stringify(reply));",
        "          };",
        "          screens.set(screenId, { screenId, feature, state: null, slots: {}, dispatch } as ChannelScreen);",
        "          if (parentId === null || slot === null) roots = [...roots, screenId];",
        "          else {",
        "            places.set(screenId, { parentId, slot });",
        "            setSlot(parentId, slot, screenId);",
        "          }",
        "          break;",
        "        }",
        "        case \"render\": {",
        "          const screen = screens.get(message.screenId);",
        "          if (!screen) return;",
        "          screens.set(message.screenId, { ...screen, state: message.state } as ChannelScreen);",
        "          break;",
        "        }",
        "        case \"unmount\": {",
        "          if (!screens.has(message.screenId)) return;",
        "          remove(message.screenId);",
        "          break;",
        "        }",
        "        case \"request\":",
        "          // 화면 트리는 바뀌지 않으므로 구독자를 부르지 않는다.",
        "          return handleRequest(message.requestId, message.port, message.method, message.args);",
        "        default:",
        "          return onError(\"RIBsChannel: unsupported message\", text);",
        "      }",
        "      for (const listener of [...listeners]) listener();",
        "    },",
        "    roots: () => roots,",
        "    screen: (screenId) => screens.get(screenId),",
        "    subscribe(listener) {",
        "      listeners.add(listener);",
        "      return () => listeners.delete(listener);",
        "    },",
        "  };",
        "}",
        "",
    ]

    static func kotlin(schema: BridgeSchema) -> [String] {
        var lines: [String] = []
        lines.append("/** 피처별 자식 슬롯. 값은 그 슬롯에 올라간 자식 화면의 screenId다(#46). */")
        for feature in schema.features where !feature.slots.isEmpty {
            let fields = feature.slots.map { "val \($0): String? = null" }.joined(separator: ", ")
            lines.append("data class \(feature.featureName)Slots(\(fields))")
        }
        lines.append("")
        lines.append("/** 채널 화면 하나. `state`는 첫 `render` 전까지 null이다. 바뀔 때마다 새 객체다. */")
        lines.append("sealed interface ChannelScreen {")
        lines.append("    val screenId: String")
        lines.append("}")
        lines.append("")
        for feature in schema.features {
            var params = [
                "override val screenId: String",
                "val state: \(feature.stateTypeName)?",
            ]
            if !feature.slots.isEmpty {
                params.append("val slots: \(feature.featureName)Slots")
            }
            params.append("val dispatch: (\(feature.actionTypeName)) -> Unit")
            lines.append("data class \(feature.featureName)ChannelScreen(")
            lines.append(contentsOf: params.map { "    \($0)," })
            lines.append(") : ChannelScreen")
            lines.append("")
        }
        lines.append(contentsOf: KotlinShellGenerator.lines(schema: schema))
        lines.append(contentsOf: kotlinStoreHead)
        for feature in schema.features {
            let slots = feature.slots.isEmpty ? "" : "\(feature.featureName)Slots(), "
            lines.append("            \"\(feature.featureName)\" -> \(feature.featureName)ChannelScreen(screenId, null, \(slots)dispatch = { action(screenId, it.toJson()) })")
        }
        lines.append(contentsOf: [
            "            else -> error(\"Unknown channel feature: $feature\")",
            "        }",
            "        if (parentId == null || slot == null) {",
            "            screens[screenId] = screen",
            "            roots = roots + screenId",
            "            return",
            "        }",
            "        val parent = requireNotNull(screens[parentId]) { \"Channel parent $parentId is not mounted\" }",
            "        screens[parentId] = withSlot(parent, slot, screenId)",
            "        screens[screenId] = screen",
            "        places[screenId] = parentId to slot",
            "    }",
            "",
            "    private fun render(screenId: String, state: JSONObject) {",
            "        screens[screenId] = when (val screen = screens[screenId]) {",
        ])
        for feature in schema.features {
            let type = "\(feature.featureName)ChannelScreen"
            lines.append("            is \(type) -> screen.copy(state = \(feature.stateTypeName).fromJson(state))")
        }
        lines.append(contentsOf: [
            "            null -> return",
            "        }",
            "    }",
            "",
            "    /** 자식부터 지운다. Swift도 자식을 먼저 내리지만, 부모만 내려와도 트리가 남지 않게 한다. */",
            "    private fun remove(screenId: String) {",
            "        places.filterValues { it.first == screenId }.keys.toList().forEach(::remove)",
            "        val place = places.remove(screenId)",
            "        if (place == null) {",
            "            roots = roots - screenId",
            "        } else {",
            "            val parent = screens[place.first]",
            "            if (parent != null && slotOf(parent, place.second) == screenId) screens[place.first] = withSlot(parent, place.second, null)",
            "        }",
            "        screens.remove(screenId)",
            "    }",
            "",
            "    private fun withSlot(parent: ChannelScreen, slot: String, child: String?): ChannelScreen = when (parent) {",
        ])
        for feature in schema.features where !feature.slots.isEmpty {
            lines.append("        is \(feature.featureName)ChannelScreen -> when (slot) {")
            for slot in feature.slots {
                lines.append("            \"\(slot)\" -> parent.copy(slots = parent.slots.copy(\(slot) = child))")
            }
            lines.append("            else -> error(\"Unknown slot '$slot' in \(feature.featureName)\")")
            lines.append("        }")
        }
        lines.append(contentsOf: [
            "        else -> error(\"Channel screen ${parent.screenId} has no slot '$slot'\")",
            "    }",
            "",
            "    private fun slotOf(parent: ChannelScreen, slot: String): String? = when (parent) {",
        ])
        for feature in schema.features where !feature.slots.isEmpty {
            lines.append("        is \(feature.featureName)ChannelScreen -> when (slot) {")
            for slot in feature.slots {
                lines.append("            \"\(slot)\" -> parent.slots.\(slot)")
            }
            lines.append("            else -> null")
            lines.append("        }")
        }
        lines.append(contentsOf: [
            "        else -> null",
            "    }",
            "",
        ])
        lines.append(contentsOf: KotlinShellGenerator.storeLines(schema: schema))
        lines.append(contentsOf: kotlinStoreTail)
        return lines
    }

    private static let kotlinStoreTail: [String] = [
        "    /** 처리가 `reply`를 두 번 불러도 응답은 한 번만 보낸다. */",
        "    private fun request(requestId: String, port: String, method: String, args: JSONObject) {",
        "        val replied = java.util.concurrent.atomic.AtomicBoolean(false)",
        "        val reply: (JSONObject) -> Unit = { result ->",
        "            if (replied.compareAndSet(false, true)) {",
        "                val message = JSONObject().put(\"v\", 1).put(\"op\", \"response\").put(\"requestId\", requestId).put(\"result\", result)",
        "                onMain { receive(message.toString()) }",
        "            }",
        "        }",
        "        val transport = { message: String -> reply(JSONObject().put(\"kind\", \"transport\").put(\"message\", message)) }",
        "        val handled = try {",
        "            callShell(port, method, args, reply)",
        "        } catch (error: Exception) {",
        "            return transport(error.toString())",
        "        }",
        "        if (!handled) transport(\"RIBsChannel: no shell handler for $port.$method\")",
        "    }",
        "",
        "    private fun <T, E> shellResultJson(result: ShellResult<T, E>, value: (T) -> Any?, error: (E) -> JSONObject): JSONObject = when (result) {",
        "        is ShellResult.Success -> JSONObject().put(\"kind\", \"success\").put(\"value\", value(result.value))",
        "        is ShellResult.Failure -> JSONObject().put(\"kind\", \"failure\").put(\"error\", error(result.error))",
        "        is ShellResult.Transport -> JSONObject().put(\"kind\", \"transport\").put(\"message\", result.message)",
        "    }",
        "}",
        "",
    ]

    private static let kotlinStoreHead: [String] = [
        "/**",
        " * 화면 id 트리를 들고 있는 앱 채널 스토어(ADR-0041). Swift가 보낸 메시지를 `send`로 받는다.",
        " * 화면의 `dispatch`는 액션 메시지를 `receive`로 넘긴다. Swift는 메인 스레드에서 받으므로 `onMain`이 그 스레드로 넘긴다.",
        " * `send`는 메인 스레드에서만 부른다.",
        " * `request`는 `shell`의 셸 기능에 넘기고 결과를 `response`로 돌려준다. 처리할 곳이 없거나 처리 중 예외가 나면 `transport`로 답한다(ADR-0043).",
        " */",
        "class ChannelStore(",
        "    private val receive: (String) -> Unit,",
        "    private val onMain: (() -> Unit) -> Unit = { it() },",
        "    private val shell: ChannelShell = ChannelShell(),",
        ") {",
        "    private val screens = HashMap<String, ChannelScreen>()",
        "    private val places = LinkedHashMap<String, Pair<String, String>>()",
        "    private val listeners = mutableListOf<() -> Unit>()",
        "",
        "    /** 부모 없이 올라간 화면 id. 올라간 순서다. */",
        "    var roots: List<String> = emptyList()",
        "        private set",
        "",
        "    fun screen(screenId: String): ChannelScreen? = screens[screenId]",
        "",
        "    /** 메시지 하나를 반영할 때마다 부른다. 돌려준 함수를 부르면 구독을 끊는다. */",
        "    fun subscribe(listener: () -> Unit): () -> Unit {",
        "        listeners += listener",
        "        return { listeners -= listener }",
        "    }",
        "",
        "    fun send(message: String) {",
        "        val json = JSONObject(message)",
        "        require(json.optInt(\"v\") == 1) { \"Unsupported channel message version: $message\" }",
        "        when (val op = json.getString(\"op\")) {",
        "            \"mount\" -> mount(json.getString(\"screenId\"), json.getString(\"feature\"), json.stringOrNull(\"parentId\"), json.stringOrNull(\"slot\"))",
        "            \"render\" -> json.getString(\"screenId\").let { if (screens.containsKey(it)) render(it, json.getJSONObject(\"state\")) else return }",
        "            \"unmount\" -> json.getString(\"screenId\").let { if (screens.containsKey(it)) remove(it) else return }",
        "            // 화면 트리는 바뀌지 않으므로 구독자를 부르지 않는다.",
        "            \"request\" -> return request(json.getString(\"requestId\"), json.getString(\"port\"), json.getString(\"method\"), json.optJSONObject(\"args\") ?: JSONObject())",
        "            else -> error(\"Unsupported channel op '$op': $message\")",
        "        }",
        "        listeners.toList().forEach { it() }",
        "    }",
        "",
        "    private fun JSONObject.stringOrNull(name: String): String? = if (isNull(name)) null else getString(name)",
        "",
        "    private fun action(screenId: String, action: JSONObject) {",
        "        val message = JSONObject().put(\"v\", 1).put(\"op\", \"action\").put(\"screenId\", screenId).put(\"action\", action)",
        "        onMain { receive(message.toString()) }",
        "    }",
        "",
        "    private fun mount(screenId: String, feature: String, parentId: String?, slot: String?) {",
        "        if (screens.containsKey(screenId)) remove(screenId)",
        "        val screen: ChannelScreen = when (feature) {",
    ]
}
