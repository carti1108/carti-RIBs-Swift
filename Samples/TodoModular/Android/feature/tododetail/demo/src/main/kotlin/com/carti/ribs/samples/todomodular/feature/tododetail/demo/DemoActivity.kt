package com.carti.ribs.samples.todomodular.feature.tododetail.demo

import androidx.compose.runtime.Composable
import com.carti.ribs.samples.todomodular.core.RibActivity
import com.carti.ribs.samples.todomodular.core.RibTreeStarter
import com.carti.ribs.samples.todomodular.core.SwiftBridge
import com.carti.ribs.samples.todomodular.feature.tododetail.adapter.TodoDetailScreen
import com.carti.ribs.samples.todomodular.generated.ChannelScreen
import com.carti.ribs.samples.todomodular.generated.TodoDetailChannelScreen

/** TodoDetail 피처만 띄운다. 부모에게 갈 이벤트는 화면 아래에 보인다. */
class DemoActivity : RibActivity() {
    override val startTree: RibTreeStarter = { _, delay, onRender ->
        SwiftBridge.startDemo("todoDetail", delay, onRender)
        false
    }

    @Composable
    override fun FeatureScreen(screen: ChannelScreen) {
        when (screen) {
            is TodoDetailChannelScreen -> TodoDetailScreen(screen)
            else -> error("Unexpected channel screen in TodoDetail demo: ${screen.screenId}")
        }
    }
}
