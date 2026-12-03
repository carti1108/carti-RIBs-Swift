package com.carti.ribs.samples.todomodular.feature.loggedin.adapter

import androidx.compose.runtime.Composable
import com.carti.ribs.samples.todomodular.core.ChannelScreenView
import com.carti.ribs.samples.todomodular.feature.loggedin.ui.LoggedInView
import com.carti.ribs.samples.todomodular.generated.LoggedInChannelScreen
import com.carti.ribs.samples.todomodular.generated.LoggedInViewAction
import com.carti.ribs.samples.todomodular.generated.LoggedInViewState

/**
 * 자식은 `LoggedInSlot`의 두 자리다(ADR-0041). 이 셸은 상세가 있으면 목록 대신 상세를 보여 준다.
 * 자식이 어떤 피처인지는 모르고 [ChannelScreenView]에 id만 넘긴다.
 */
@Composable
fun LoggedInScreen(screen: LoggedInChannelScreen) {
    val state = screen.state ?: LoggedInViewState(userName = "", sessionSeconds = 0)
    LoggedInView(
        userName = state.userName,
        sessionSeconds = state.sessionSeconds,
        onLogout = { screen.dispatch(LoggedInViewAction.LogoutTapped) },
        child = { ChannelScreenView(screen.slots.detail ?: screen.slots.list) },
    )
}
