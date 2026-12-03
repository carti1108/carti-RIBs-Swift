package com.carti.ribs.samples.todomodular.feature.loggedin.adapter

import androidx.compose.runtime.Composable
import com.carti.ribs.samples.todomodular.core.AppChannel
import com.carti.ribs.samples.todomodular.feature.loggedin.ui.LoggedInView
import com.carti.ribs.samples.todomodular.generated.LoggedInViewAction
import com.carti.ribs.samples.todomodular.generated.LoggedInViewState

/** Swift `LoggedInAndroidViewFactory.kind`와 같은 문자열. */
const val LOGGED_IN_KIND = "loggedIn"

/** 자식 화면(목록·상세)은 화면 트리의 `child`에서 온다. 순수 뷰에는 슬롯으로 넘긴다. */
@Composable
fun LoggedInScreen(channelScreenId: String, child: @Composable () -> Unit) {
    val view = AppChannel.loggedIn
    val state = view.state(channelScreenId) ?: LoggedInViewState(userName = "", sessionSeconds = 0)
    LoggedInView(
        userName = state.userName,
        sessionSeconds = state.sessionSeconds,
        onLogout = { view.dispatch(channelScreenId, LoggedInViewAction.LogoutTapped) },
        child = child,
    )
}
