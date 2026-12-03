package com.carti.ribs.samples.todomodular.feature.loggedout.adapter

import androidx.compose.runtime.Composable
import com.carti.ribs.samples.todomodular.core.AppChannel
import com.carti.ribs.samples.todomodular.feature.loggedout.ui.LoggedOutView
import com.carti.ribs.samples.todomodular.generated.LoggedOutViewAction
import com.carti.ribs.samples.todomodular.generated.LoggedOutViewState

/** Swift `LoggedOutAndroidViewFactory.kind`와 같은 문자열. */
const val LOGGED_OUT_KIND = "loggedOut"

/** 앱 채널(ADR-0037)에서 상태를 받고 액션을 보내 순수 뷰(`:feature:loggedout:ui`)에 넘긴다. */
@Composable
fun LoggedOutScreen(channelScreenId: String) {
    val view = AppChannel.loggedOut
    val state = view.state(channelScreenId) ?: LoggedOutViewState(errorMessage = null, isLoading = false)
    LoggedOutView(
        errorMessage = state.errorMessage,
        isLoading = state.isLoading,
        onLogin = { rawName -> view.dispatch(channelScreenId, LoggedOutViewAction.LoginTapped(rawName = rawName)) },
    )
}
