package com.carti.ribs.samples.todomodular.feature.loggedout.demo

import androidx.compose.runtime.Composable
import com.carti.ribs.samples.todomodular.core.RibActivity
import com.carti.ribs.samples.todomodular.core.RibTreeStarter
import com.carti.ribs.samples.todomodular.core.SwiftBridge
import com.carti.ribs.samples.todomodular.feature.loggedout.adapter.LoggedOutScreen
import com.carti.ribs.samples.todomodular.generated.ChannelScreen
import com.carti.ribs.samples.todomodular.generated.LoggedOutChannelScreen

/** LoggedOut 피처만 띄운다. 부모에게 갈 이벤트는 화면 아래에 보인다. */
class DemoActivity : RibActivity() {
    override val startTree: RibTreeStarter = { _, delay, onRender ->
        SwiftBridge.startDemo("loggedOut", delay, onRender)
        false
    }

    @Composable
    override fun FeatureScreen(screen: ChannelScreen) {
        when (screen) {
            is LoggedOutChannelScreen -> LoggedOutScreen(screen)
            else -> error("Unexpected channel screen in LoggedOut demo: ${screen.screenId}")
        }
    }
}
