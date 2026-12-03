package com.carti.ribs.samples.todomodular.core

import android.os.Handler
import android.os.Looper
import androidx.compose.runtime.mutableStateMapOf
import com.carti.ribs.samples.todomodular.generated.ChannelDispatcher
import com.carti.ribs.samples.todomodular.generated.ChannelFeatureView
import com.carti.ribs.samples.todomodular.generated.ChannelFeatureViews
import com.carti.ribs.samples.todomodular.generated.LoggedInViewAction
import com.carti.ribs.samples.todomodular.generated.LoggedInViewState
import com.carti.ribs.samples.todomodular.generated.LoggedOutViewAction
import com.carti.ribs.samples.todomodular.generated.LoggedOutViewState
import com.carti.ribs.samples.todomodular.generated.TodoDetailViewAction
import com.carti.ribs.samples.todomodular.generated.TodoDetailViewState
import com.carti.ribs.samples.todomodular.generated.TodoListViewAction
import com.carti.ribs.samples.todomodular.generated.TodoListViewState
import org.json.JSONObject

/**
 * 피처 뷰 하나를 Compose 상태로 들고 있는다. 화면 Composable은 트리 노드의 `channelScreenId`로 상태를 읽고 액션을 보낸다.
 */
class ComposeFeatureView<State, Action> : ChannelFeatureView<State, Action> {
    private val states = mutableStateMapOf<String, State>()
    private val dispatchers = HashMap<String, (Action) -> Unit>()

    override fun mount(screenId: String, dispatch: (Action) -> Unit) {
        dispatchers[screenId] = dispatch
    }

    override fun render(screenId: String, state: State) {
        states[screenId] = state
    }

    override fun unmount(screenId: String) {
        states.remove(screenId)
        dispatchers.remove(screenId)
    }

    /** 첫 `render` 전이나 내려간 뒤에는 null이다. */
    fun state(screenId: String): State? = states[screenId]

    /** 내려간 화면의 액션은 버린다. */
    fun dispatch(screenId: String, action: Action) {
        dispatchers[screenId]?.invoke(action)
    }

    internal fun clear() {
        states.clear()
        dispatchers.clear()
    }
}

/**
 * 앱 채널의 Kotlin 쪽 끝(ADR-0037). 메시지 해석과 피처별 분배는 생성 디스패처(`ChannelDispatcher`)가 한다.
 * Swift는 메인 스레드에서 메시지를 받으므로 액션은 메인 Looper로 넘겨 보낸다.
 */
object AppChannel {
    val loggedOut = ComposeFeatureView<LoggedOutViewState, LoggedOutViewAction>()
    val loggedIn = ComposeFeatureView<LoggedInViewState, LoggedInViewAction>()
    val todoList = ComposeFeatureView<TodoListViewState, TodoListViewAction>()
    val todoDetail = ComposeFeatureView<TodoDetailViewState, TodoDetailViewAction>()

    private val mainHandler = Handler(Looper.getMainLooper())

    private val dispatcher = ChannelDispatcher(
        ChannelFeatureViews(loggedOut = loggedOut, loggedIn = loggedIn, todoList = todoList, todoDetail = todoDetail),
        receive = SwiftBridge::sendChannelMessage,
        onMain = { block -> if (Looper.myLooper() == Looper.getMainLooper()) block() else mainHandler.post(block) },
    )

    /** Swift가 `SwiftBridge.onChannelMessage`로 보낸 메시지 하나. */
    fun receive(message: String) {
        dispatcher.send(message)
    }

    internal fun clear() {
        listOf(loggedOut, loggedIn, todoList, todoDetail).forEach { it.clear() }
    }
}

/** 화면 트리 노드의 채널 화면 id. Swift `ChannelBridgedScreen.channelScreenIdKey`와 같은 키. */
fun channelScreenId(node: JSONObject): String = node.getString("channelScreenId")
