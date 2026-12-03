package com.carti.ribs.samples.todomodular.feature.todolist.adapter

import androidx.compose.runtime.Composable
import com.carti.ribs.samples.todomodular.feature.todolist.ui.TodoItem
import com.carti.ribs.samples.todomodular.feature.todolist.ui.TodoListView
import com.carti.ribs.samples.todomodular.generated.TodoListChannelScreen
import com.carti.ribs.samples.todomodular.generated.TodoListViewAction
import com.carti.ribs.samples.todomodular.generated.TodoListViewState

@Composable
fun TodoListScreen(screen: TodoListChannelScreen) {
    val state = screen.state
        ?: TodoListViewState(todos = emptyList(), isLoading = false, errorMessage = null, notice = null)
    TodoListView(
        todos = state.todos.map { TodoItem(it.id, it.title, it.isDone) },
        onSelect = { id -> screen.dispatch(TodoListViewAction.TodoTapped(id = id)) },
        isLoading = state.isLoading,
        errorMessage = state.errorMessage,
        notice = state.notice,
        onRetry = { screen.dispatch(TodoListViewAction.RetryTapped) },
    )
}
