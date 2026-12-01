package com.carti.ribs.samples.todomodular.feature.loggedout.adapter

import androidx.compose.runtime.Composable
import com.carti.ribs.samples.todomodular.core.AppChannel
import com.carti.ribs.samples.todomodular.core.rememberChannelScreenState
import com.carti.ribs.samples.todomodular.feature.loggedout.ui.LoggedOutView
import com.carti.ribs.samples.todomodular.generated.LoggedOutViewAction
import com.carti.ribs.samples.todomodular.generated.LoggedOutViewState
import org.json.JSONObject

/** Swift `LoggedOutAndroidViewFactory.kind`와 같은 문자열. */
const val LOGGED_OUT_KIND = "loggedOut"

/** 화면 트리 노드에서 채널 화면 id를 꺼낸다. Swift `LoggedOutAndroidScreen.channelScreenIdKey`와 같은 키. */
fun loggedOutChannelScreenId(node: JSONObject): String = node.getString("channelScreenId")

/** 앱 채널(ADR-0037)에서 상태를 받고 액션을 보내 순수 뷰(`:feature:loggedout:ui`)에 넘긴다. */
@Composable
fun LoggedOutScreen(channelScreenId: String) {
    val state = rememberChannelScreenState(
        screenId = channelScreenId,
        initial = LoggedOutViewState(errorMessage = null, isLoading = false),
        decode = LoggedOutViewState::fromJson,
    )
    LoggedOutView(
        errorMessage = state.errorMessage,
        isLoading = state.isLoading,
        onLogin = { rawName ->
            AppChannel.dispatch(channelScreenId, LoggedOutViewAction.LoginTapped(rawName = rawName).toJson())
        },
    )
}
