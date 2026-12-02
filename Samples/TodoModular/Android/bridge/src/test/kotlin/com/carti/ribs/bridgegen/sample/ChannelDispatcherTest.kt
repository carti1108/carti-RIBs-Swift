package com.carti.ribs.bridgegen.sample

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test

/** 생성 디스패처(#44)가 메시지를 `screenId`별로 피처 뷰에 나눠 주고 액션을 돌려주는지 확인한다. */
class ChannelDispatcherTest {
    private class RecordingView : ChannelFeatureView<SampleViewState, SampleViewAction> {
        val log = mutableListOf<String>()
        val dispatchers = mutableMapOf<String, (SampleViewAction) -> Unit>()

        override fun mount(screenId: String, dispatch: (SampleViewAction) -> Unit) {
            log += "mount $screenId"
            dispatchers[screenId] = dispatch
        }

        override fun render(screenId: String, state: SampleViewState) {
            log += "render $screenId ${state.title}"
        }

        override fun unmount(screenId: String) {
            log += "unmount $screenId"
        }
    }

    private val state: JSONObject by lazy {
        val root = java.io.File(checkNotNull(System.getProperty("wireFixtures")))
        JSONObject(java.io.File(root, "values/SampleViewState.json").readText())
    }

    private fun message(op: String, vararg fields: Pair<String, Any>): String =
        JSONObject().put("v", 1).put("op", op).apply { fields.forEach { (k, v) -> put(k, v) } }.toString()

    @Test
    fun 메시지가순서대로오면_피처뷰에같은순서로전달하고액션을돌려주는지() {
        // given
        val view = RecordingView()
        val received = mutableListOf<String>()
        val dispatcher = ChannelDispatcher(ChannelFeatureViews(sample = view), receive = { received += it })

        // when
        dispatcher.send(message("mount", "screenId" to "1", "feature" to "Sample"))
        dispatcher.send(message("render", "screenId" to "1", "state" to state))
        view.dispatchers.getValue("1")(SampleViewAction.Refresh)
        dispatcher.send(message("unmount", "screenId" to "1"))

        // then
        assertEquals(listOf("mount 1", "render 1 ${state.getString("title")}", "unmount 1"), view.log)
        assertEquals(1, received.size)
        val action = JSONObject(received.single())
        assertEquals(listOf(1, "action", "1", "refresh"), listOf(action.getInt("v"), action.getString("op"), action.getString("screenId"), action.getJSONObject("action").getString("kind")))
    }

    @Test
    fun 내려간화면으로render가오면_뷰에전달하지않는지() {
        // given
        val view = RecordingView()
        val dispatcher = ChannelDispatcher(ChannelFeatureViews(sample = view), receive = {})
        dispatcher.send(message("mount", "screenId" to "1", "feature" to "Sample"))
        dispatcher.send(message("unmount", "screenId" to "1"))

        // when
        dispatcher.send(message("render", "screenId" to "1", "state" to state))

        // then
        assertEquals(listOf("mount 1", "unmount 1"), view.log)
    }

    @Test
    fun 액션을보내면_onMain을거쳐receive를부르는지() {
        // given
        val view = RecordingView()
        val order = mutableListOf<String>()
        val dispatcher = ChannelDispatcher(
            ChannelFeatureViews(sample = view),
            receive = { order += "receive" },
            onMain = { block -> order += "onMain"; block() },
        )
        dispatcher.send(message("mount", "screenId" to "1", "feature" to "Sample"))

        // when
        view.dispatchers.getValue("1")(SampleViewAction.Refresh)

        // then
        assertEquals(listOf("onMain", "receive"), order)
    }
}
