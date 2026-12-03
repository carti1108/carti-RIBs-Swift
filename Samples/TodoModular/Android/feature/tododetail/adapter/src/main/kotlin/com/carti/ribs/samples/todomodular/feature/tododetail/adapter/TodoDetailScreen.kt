package com.carti.ribs.samples.todomodular.feature.tododetail.adapter

import androidx.compose.runtime.Composable
import com.carti.ribs.samples.todomodular.core.AppChannel
import com.carti.ribs.samples.todomodular.feature.tododetail.ui.TodoDetailView
import com.carti.ribs.samples.todomodular.generated.TodoDetailViewAction
import com.carti.ribs.samples.todomodular.generated.TodoDetailViewState

/** Swift `TodoDetailAndroidViewFactory.kind`와 같은 문자열. */
const val TODO_DETAIL_KIND = "todoDetail"

@Composable
fun TodoDetailScreen(channelScreenId: String) {
    val view = AppChannel.todoDetail
    val state = view.state(channelScreenId) ?: TodoDetailViewState(title = "", isDone = false, notice = null)
    TodoDetailView(
        title = state.title,
        isDone = state.isDone,
        notice = state.notice,
        onBack = { view.dispatch(channelScreenId, TodoDetailViewAction.BackTapped) },
        onToggleDone = { view.dispatch(channelScreenId, TodoDetailViewAction.ToggleDoneTapped) },
    )
}
