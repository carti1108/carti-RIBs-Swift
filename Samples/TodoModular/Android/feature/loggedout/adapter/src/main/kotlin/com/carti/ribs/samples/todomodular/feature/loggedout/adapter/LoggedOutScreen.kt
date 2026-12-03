package com.carti.ribs.samples.todomodular.feature.loggedout.adapter

import androidx.compose.runtime.Composable
import com.carti.ribs.samples.todomodular.feature.loggedout.ui.LoggedOutView
import com.carti.ribs.samples.todomodular.generated.LoggedOutChannelScreen
import com.carti.ribs.samples.todomodular.generated.LoggedOutViewAction
import com.carti.ribs.samples.todomodular.generated.LoggedOutViewState

/** 앱 채널(ADR-0037)에서 상태를 받고 액션을 보내 순수 뷰(`:feature:loggedout:ui`)에 넘긴다. */
@Composable
fun LoggedOutScreen(screen: LoggedOutChannelScreen) {
    val state = screen.state ?: LoggedOutViewState(errorMessage = null, isLoading = false)
    LoggedOutView(
        errorMessage = state.errorMessage,
        isLoading = state.isLoading,
        onLogin = { rawName -> screen.dispatch(LoggedOutViewAction.LoginTapped(rawName = rawName)) },
    )
}
