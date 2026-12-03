package com.carti.ribs.samples.todomodular.core

import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import com.carti.ribs.samples.todomodular.generated.ChannelScreen
import com.carti.ribs.samples.todomodular.generated.ChannelShell
import com.carti.ribs.samples.todomodular.generated.ChannelStore

/**
 * 앱 채널의 Kotlin 쪽 끝(ADR-0037). 화면 id 트리와 상태는 생성 스토어(`ChannelStore`)가 든다(ADR-0041).
 * Swift는 메인 스레드에서 메시지를 받으므로 액션과 셸 기능 응답은 메인 Looper로 넘겨 보낸다.
 */
object AppChannel {
    private val mainHandler = Handler(Looper.getMainLooper())

    /** 스토어가 메시지를 반영할 때마다 오른다. Compose가 읽어 다시 그릴 때를 안다. */
    private var revision by mutableIntStateOf(0)

    private var store = newStore(ChannelShell())

    /** 내려간 스토어로 늦게 온 셸 기능 응답은 Swift에 보내지 않는다. 새 채널의 요청 id와 겹칠 수 있다. */
    private fun newStore(shell: ChannelShell): ChannelStore {
        lateinit var created: ChannelStore
        created = ChannelStore(
            receive = { message -> if (store === created) SwiftBridge.sendChannelMessage(message) },
            onMain = { block -> if (Looper.myLooper() == Looper.getMainLooper()) block() else mainHandler.post(block) },
            shell = shell,
        ).also { it.subscribe { revision++ } }
        return created
    }

    /** Swift가 채널로 부를 셸 기능을 정한다. `SwiftBridge.start` 전에 메인 스레드에서 부른다. */
    internal fun useShell(shell: ChannelShell) {
        store = newStore(shell)
        revision++
    }

    /** Swift가 `SwiftBridge.onChannelMessage`로 보낸 메시지 하나. */
    fun receive(message: String) {
        store.send(message)
    }

    /** 부모 없이 올라간 화면 id. Compose에서 읽으면 바뀔 때 다시 그린다. */
    val roots: List<String> get() = revision.let { store.roots }

    /** 올라가 있지 않으면 null. Compose에서 읽으면 바뀔 때 다시 그린다. */
    fun screen(screenId: String): ChannelScreen? = revision.let { store.screen(screenId) }

    internal fun clear() {
        store = newStore(ChannelShell())
        revision++
    }
}

/** 채널 화면 하나를 피처 어댑터의 Composable로 잇는다. 전체 앱과 단독 실행 앱이 [RibActivity.FeatureScreen]으로 준다. */
val LocalChannelScreenContent = staticCompositionLocalOf<@Composable (ChannelScreen) -> Unit> {
    error("RIBsChannel: ChannelScreenView must be inside RibActivity")
}

/**
 * 화면 id 하나를 그 피처의 Composable로 그린다. id가 없거나 화면이 내려갔으면 그리지 않는다.
 * 부모 피처 어댑터는 자기 슬롯의 자식 id를 이걸로 그린다. 화면마다 id로 정체성을 줘서 새 화면이 오면 `remember` 상태를 버린다.
 */
@Composable
fun ChannelScreenView(screenId: String?) {
    val screen = screenId?.let(AppChannel::screen) ?: return
    val content = LocalChannelScreenContent.current
    key(screenId) { content(screen) }
}
