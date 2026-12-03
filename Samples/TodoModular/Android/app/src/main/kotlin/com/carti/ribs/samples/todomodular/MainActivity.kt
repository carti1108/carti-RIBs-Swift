package com.carti.ribs.samples.todomodular

import androidx.compose.runtime.Composable
import com.carti.ribs.samples.todomodular.core.RibActivity
import com.carti.ribs.samples.todomodular.core.RibTreeStarter
import com.carti.ribs.samples.todomodular.core.SwiftBridge
import com.carti.ribs.samples.todomodular.feature.loggedin.adapter.LoggedInScreen
import com.carti.ribs.samples.todomodular.feature.loggedout.adapter.LoggedOutScreen
import com.carti.ribs.samples.todomodular.feature.tododetail.adapter.TodoDetailScreen
import com.carti.ribs.samples.todomodular.feature.todolist.adapter.TodoListScreen
import com.carti.ribs.samples.todomodular.generated.ChannelScreen
import com.carti.ribs.samples.todomodular.generated.LoggedInChannelScreen
import com.carti.ribs.samples.todomodular.generated.LoggedOutChannelScreen
import com.carti.ribs.samples.todomodular.generated.TodoDetailChannelScreen
import com.carti.ribs.samples.todomodular.generated.TodoListChannelScreen

/** 전체 앱. 채널 화면을 피처 어댑터 모듈의 Composable로 잇는 곳은 여기뿐이다. */
class MainActivity : RibActivity() {
    override val startTree: RibTreeStarter = SwiftBridge::start

    @Composable
    override fun FeatureScreen(screen: ChannelScreen) {
        when (screen) {
            is LoggedOutChannelScreen -> LoggedOutScreen(screen)
            is LoggedInChannelScreen -> LoggedInScreen(screen)
            is TodoListChannelScreen -> TodoListScreen(screen)
            is TodoDetailChannelScreen -> TodoDetailScreen(screen)
        }
    }
}
