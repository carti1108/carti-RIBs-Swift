package com.carti.ribs.samples.todomodular.feature.loggedin.demo

import androidx.compose.runtime.Composable
import com.carti.ribs.samples.todomodular.core.RibActivity
import com.carti.ribs.samples.todomodular.core.RibTreeStarter
import com.carti.ribs.samples.todomodular.core.SwiftBridge
import com.carti.ribs.samples.todomodular.feature.loggedin.adapter.LoggedInScreen
import com.carti.ribs.samples.todomodular.feature.tododetail.adapter.TodoDetailScreen
import com.carti.ribs.samples.todomodular.feature.todolist.adapter.TodoListScreen
import com.carti.ribs.samples.todomodular.generated.ChannelScreen
import com.carti.ribs.samples.todomodular.generated.LoggedInChannelScreen
import com.carti.ribs.samples.todomodular.generated.TodoDetailChannelScreen
import com.carti.ribs.samples.todomodular.generated.TodoListChannelScreen

/** LoggedIn 피처만 띄운다. 부모에게 갈 이벤트는 화면 아래에 보인다. 자식은 가짜 의존성으로 만든 실제 목록·상세다. */
class DemoActivity : RibActivity() {
    override val startTree: RibTreeStarter = { _, delay, onRender ->
        SwiftBridge.startDemo("loggedIn", delay, onRender)
        false
    }

    @Composable
    override fun FeatureScreen(screen: ChannelScreen) {
        when (screen) {
            is LoggedInChannelScreen -> LoggedInScreen(screen)
            is TodoListChannelScreen -> TodoListScreen(screen)
            is TodoDetailChannelScreen -> TodoDetailScreen(screen)
            else -> error("Unexpected channel screen in LoggedIn demo: ${screen.screenId}")
        }
    }
}
