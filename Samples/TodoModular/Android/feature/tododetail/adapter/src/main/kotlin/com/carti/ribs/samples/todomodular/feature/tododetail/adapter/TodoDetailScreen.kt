package com.carti.ribs.samples.todomodular.feature.tododetail.adapter

import androidx.compose.runtime.Composable
import com.carti.ribs.samples.todomodular.feature.tododetail.ui.TodoDetailView
import com.carti.ribs.samples.todomodular.generated.TodoDetailChannelScreen
import com.carti.ribs.samples.todomodular.generated.TodoDetailViewAction
import com.carti.ribs.samples.todomodular.generated.TodoDetailViewState

@Composable
fun TodoDetailScreen(screen: TodoDetailChannelScreen) {
    val state = screen.state ?: TodoDetailViewState(title = "", isDone = false, notice = null)
    TodoDetailView(
        title = state.title,
        isDone = state.isDone,
        notice = state.notice,
        onBack = { screen.dispatch(TodoDetailViewAction.BackTapped) },
        onToggleDone = { screen.dispatch(TodoDetailViewAction.ToggleDoneTapped) },
    )
}
