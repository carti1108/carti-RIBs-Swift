package com.carti.ribs.samples.todomodular.core

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.OnBackPressedCallback
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.unit.dp
import androidx.core.os.bundleOf
import androidx.lifecycle.SavedStateHandle
import androidx.lifecycle.ViewModel
import androidx.lifecycle.ViewModelProvider
import androidx.lifecycle.createSavedStateHandle
import androidx.lifecycle.viewmodel.CreationExtras
import com.carti.ribs.samples.todomodular.generated.ChannelScreen
import org.json.JSONObject

/** 트리를 시작하는 방법. 저장값으로 되살렸으면 true. 전체 앱과 단독 실행 앱이 서로 다르게 넘긴다. */
typealias RibTreeStarter = (savedState: String?, loginDelayMillis: Long, onRender: (String) -> Unit) -> Boolean

/**
 * Swift RIB 트리를 소유하는 ViewModel. 화면 회전에도 트리를 유지하고, 화면을 완전히 떠날 때 내린다.
 * Swift가 보낸 루트 화면 트리(JSON, 데모 이벤트만 담는다)를 Compose 상태로 들고 있다. 피처 화면은 [AppChannel]이 든다.
 */
class RibTreeViewModel(
    start: RibTreeStarter,
    loginDelayMillis: Long,
    todoBaseUrl: String?,
    savedStateHandle: SavedStateHandle,
) : ViewModel() {
    var tree: JSONObject by mutableStateOf(JSONObject())
        private set

    init {
        val saved = savedStateHandle.get<Bundle>(KEY_RIB_STATE)?.getString(KEY_RIB_STATE)
        todoBaseUrl?.let(SwiftBridge::installHttpTransport)
        start(saved, loginDelayMillis) { tree = JSONObject(it) }
        savedStateHandle.setSavedStateProvider(KEY_RIB_STATE) { bundleOf(KEY_RIB_STATE to SwiftBridge.saveState()) }
    }

    override fun onCleared() {
        SwiftBridge.stop()
    }

    private companion object {
        const val KEY_RIB_STATE = "ribState"
    }
}

/** 시스템 뒤로 가기를 RIB 트리에 먼저 묻고, 처리하지 않으면 기본 동작(Activity 종료)을 따른다. */
private class RibBackPressedCallback(private val activity: ComponentActivity) : OnBackPressedCallback(true) {
    override fun handleOnBackPressed() {
        if (SwiftBridge.handleBackPress()) return
        isEnabled = false
        activity.onBackPressedDispatcher.onBackPressed()
        isEnabled = true
    }
}

/**
 * Swift RIB 트리 하나를 그리는 Activity의 기반. 전체 앱과 피처별 단독 실행 앱이 상속한다.
 * 채널의 맨 위 화면과 데모 이벤트는 여기서 그리고, 피처 화면은 [FeatureScreen]이 고른다(ADR-0041).
 */
abstract class RibActivity : ComponentActivity() {
    protected abstract val startTree: RibTreeStarter

    /** 채널 화면 하나를 피처 어댑터로 그린다. 자식이 있는 피처는 [ChannelScreenView]로 자식을 다시 그린다. */
    @Composable
    protected abstract fun FeatureScreen(screen: ChannelScreen)

    private val viewModel: RibTreeViewModel by lazy {
        val delay = intent.getLongExtra(EXTRA_LOGIN_DELAY_MILLIS, DEFAULT_LOGIN_DELAY_MILLIS)
        val todoBaseUrl = intent.getStringExtra(EXTRA_TODO_BASE_URL)
        val start = startTree
        ViewModelProvider(
            this,
            object : ViewModelProvider.Factory {
                @Suppress("UNCHECKED_CAST")
                override fun <T : ViewModel> create(modelClass: Class<T>, extras: CreationExtras): T =
                    RibTreeViewModel(start, delay, todoBaseUrl, extras.createSavedStateHandle()) as T
            },
        )[RibTreeViewModel::class.java]
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        onBackPressedDispatcher.addCallback(this, RibBackPressedCallback(this))
        setContent {
            MaterialTheme {
                val content: @Composable (ChannelScreen) -> Unit = { FeatureScreen(it) }
                Surface {
                    CompositionLocalProvider(LocalChannelScreenContent provides content) { RootNode(viewModel.tree) }
                }
            }
        }
    }

    @Composable
    private fun RootNode(node: JSONObject) {
        val event = node.optString("event").takeIf { node.has("event") }
        val roots = AppChannel.roots
        if (event == null) {
            roots.forEach { ChannelScreenView(it) }
            return
        }
        Column(Modifier.fillMaxSize()) {
            Column(Modifier.weight(1f)) { roots.forEach { ChannelScreenView(it) } }
            Text(event, style = MaterialTheme.typography.bodySmall, modifier = Modifier.padding(16.dp).testTag(HostTags.DEMO_EVENT))
        }
    }

    companion object {
        /** 테스트가 로딩 상태를 확실히 잡도록 응답 지연을 바꾸는 인텐트 값. */
        const val EXTRA_LOGIN_DELAY_MILLIS: String = "loginDelayMillis"

        /** 할 일 API 서버 주소(`http://host:port/api`). 주면 `HttpURLConnection`으로 요청하고, 없으면 앱 안의 샘플 서버를 쓴다. */
        const val EXTRA_TODO_BASE_URL: String = "todoBaseUrl"

        /** 샘플 서버 응답 지연. 로딩 표시를 눈으로 확인할 수 있을 만큼만 둔다. */
        const val DEFAULT_LOGIN_DELAY_MILLIS: Long = 800
    }
}

object HostTags {
    const val DEMO_EVENT = "demoEvent"
}
