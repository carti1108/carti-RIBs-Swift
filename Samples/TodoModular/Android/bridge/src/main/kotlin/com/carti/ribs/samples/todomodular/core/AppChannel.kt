package com.carti.ribs.samples.todomodular.core

import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.remember
import org.json.JSONObject

/**
 * 앱 채널의 Kotlin 쪽 끝(ADR-0037). 형식은 `docs/wire-format.md`가 원본이다.
 * Swift가 보낸 메시지에서 화면별 최신 상태를 들고, 액션을 `action` 메시지로 돌려준다.
 * 화면 배치는 #46 전까지 화면 트리가 정한다. 트리 노드의 `channelScreenId`로 상태를 찾는다.
 * 모든 호출은 메인 스레드에서 한다(Swift가 메인 스레드에서 보낸다).
 */
object AppChannel {
    private const val VERSION = 1
    private val states = mutableStateMapOf<String, JSONObject>()

    /** Swift가 `SwiftBridge.onChannelMessage`로 보낸 메시지 하나. */
    fun receive(message: String) {
        val json = JSONObject(message)
        check(json.optInt("v") == VERSION) { "Unsupported channel message version: $message" }
        val screenId = json.optString("screenId")
        when (val op = json.getString("op")) {
            "mount" -> Unit
            "render" -> states[screenId] = json.getJSONObject("state")
            "unmount" -> states.remove(screenId)
            "request" -> error("Ports are not supported yet (#45): $message")
            else -> error("Unknown channel op '$op': $message")
        }
    }

    /** 사용자의 액션을 Swift로 보낸다. */
    fun dispatch(screenId: String, action: JSONObject) {
        val message = JSONObject()
            .put("v", VERSION)
            .put("op", "action")
            .put("screenId", screenId)
            .put("action", action)
        SwiftBridge.sendChannelMessage(message.toString())
    }

    internal fun clear() {
        states.clear()
    }

    internal fun state(screenId: String): JSONObject? = states[screenId]
}

/** 채널 화면의 최신 상태. 첫 `render` 전이나 내려간 뒤에는 `initial`이다. */
@Composable
fun <State> rememberChannelScreenState(
    screenId: String,
    initial: State,
    decode: (JSONObject) -> State,
): State {
    val json = AppChannel.state(screenId)
    return remember(screenId, json) { json?.let(decode) ?: initial }
}
