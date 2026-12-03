package com.carti.ribs.samples.todomodular.feature.todolist.adapter

import androidx.compose.runtime.Composable
import com.carti.ribs.samples.todomodular.core.AppChannel
import com.carti.ribs.samples.todomodular.feature.todolist.ui.TodoItem
import com.carti.ribs.samples.todomodular.feature.todolist.ui.TodoListView
import com.carti.ribs.samples.todomodular.generated.TodoListViewAction
import com.carti.ribs.samples.todomodular.generated.TodoListViewState

/** Swift `TodoListAndroidViewFactory.kind`와 같은 문자열. */
const val TODO_LIST_KIND = "todoList"

@Composable
fun TodoListScreen(channelScreenId: String) {
    val view = AppChannel.todoList
    val state = view.state(channelScreenId)
        ?: TodoListViewState(todos = emptyList(), isLoading = false, errorMessage = null, notice = null)
    TodoListView(
        todos = state.todos.map { TodoItem(it.id, it.title, it.isDone) },
        onSelect = { id -> view.dispatch(channelScreenId, TodoListViewAction.TodoTapped(id = id)) },
        isLoading = state.isLoading,
        errorMessage = state.errorMessage,
        notice = state.notice,
        onRetry = { view.dispatch(channelScreenId, TodoListViewAction.RetryTapped) },
    )
}
