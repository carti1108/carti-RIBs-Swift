package com.carti.ribs.samples.todomodular.feature.todolist.demo

import androidx.compose.runtime.Composable
import com.carti.ribs.samples.todomodular.core.RibActivity
import com.carti.ribs.samples.todomodular.core.RibTreeStarter
import com.carti.ribs.samples.todomodular.core.SwiftBridge
import com.carti.ribs.samples.todomodular.feature.todolist.adapter.TodoListScreen
import com.carti.ribs.samples.todomodular.generated.ChannelScreen
import com.carti.ribs.samples.todomodular.generated.TodoListChannelScreen

/** TodoList 피처만 띄운다. 부모에게 갈 이벤트는 화면 아래에 보인다. */
class DemoActivity : RibActivity() {
    override val startTree: RibTreeStarter = { _, delay, onRender ->
        SwiftBridge.startDemo("todoList", delay, onRender)
        false
    }

    @Composable
    override fun FeatureScreen(screen: ChannelScreen) {
        when (screen) {
            is TodoListChannelScreen -> TodoListScreen(screen)
            else -> error("Unexpected channel screen in TodoList demo: ${screen.screenId}")
        }
    }
}
