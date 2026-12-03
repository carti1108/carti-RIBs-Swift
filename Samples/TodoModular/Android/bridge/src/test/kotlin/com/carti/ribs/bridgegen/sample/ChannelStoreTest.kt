package com.carti.ribs.bridgegen.sample

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotSame
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Test

/** 생성 스토어(#46)가 화면 id 트리와 상태를 들고, 액션을 돌려주는지 확인한다. */
class ChannelStoreTest {
    private val state: JSONObject by lazy {
        val root = java.io.File(checkNotNull(System.getProperty("wireFixtures")))
        JSONObject(java.io.File(root, "values/SampleViewState.json").readText())
    }

    private fun message(op: String, vararg fields: Pair<String, Any>): String =
        JSONObject().put("v", 1).put("op", op).apply { fields.forEach { (k, v) -> put(k, v) } }.toString()

    private fun ChannelStore.sample(screenId: String): SampleChannelScreen? = screen(screenId) as SampleChannelScreen?

    @Test
    fun 맨위화면이mount되고render되면_roots와상태를담고액션을돌려주는지() {
        // given
        val received = mutableListOf<String>()
        val store = ChannelStore(receive = { received += it })

        // when
        store.send(message("mount", "screenId" to "1", "feature" to "Sample"))
        val beforeRender = store.sample("1")?.state
        store.send(message("render", "screenId" to "1", "state" to state))
        store.sample("1")!!.dispatch(SampleViewAction.Refresh)

        // then
        assertNull(beforeRender)
        assertEquals(listOf("1"), store.roots)
        assertEquals(state.getString("title"), store.sample("1")?.state?.title)
        val action = JSONObject(received.single())
        assertEquals(listOf(1, "action", "1", "refresh"), listOf(action.getInt("v"), action.getString("op"), action.getString("screenId"), action.getJSONObject("action").getString("kind")))
    }

    @Test
    fun 부모가있을때_자식이슬롯에mount되면_부모slots에자식id를담고roots에넣지않는지() {
        // given
        val store = ChannelStore(receive = {})
        store.send(message("mount", "screenId" to "1", "feature" to "Sample"))

        // when
        store.send(message("mount", "screenId" to "2", "feature" to "Sample", "parentId" to "1", "slot" to "aside"))

        // then
        assertEquals(SampleSlots(aside = "2"), store.sample("1")?.slots)
        assertEquals(listOf("1"), store.roots)
    }

    @Test
    fun 자식이있는부모가있을때_자식이unmount되면_부모슬롯만비우는지() {
        // given
        val store = ChannelStore(receive = {})
        store.send(message("mount", "screenId" to "1", "feature" to "Sample"))
        store.send(message("mount", "screenId" to "2", "feature" to "Sample", "parentId" to "1", "slot" to "main"))
        val parentBefore = store.sample("1")

        // when
        store.send(message("unmount", "screenId" to "2"))

        // then
        assertEquals(SampleSlots(), store.sample("1")?.slots)
        assertNotSame(parentBefore, store.sample("1"))
        assertNull(store.screen("2"))
    }

    @Test
    fun 자식이있는부모가있을때_부모가unmount되면_자식도지우고roots에서빼는지() {
        // given
        val store = ChannelStore(receive = {})
        store.send(message("mount", "screenId" to "1", "feature" to "Sample"))
        store.send(message("mount", "screenId" to "2", "feature" to "Sample", "parentId" to "1", "slot" to "main"))

        // when
        store.send(message("unmount", "screenId" to "1"))

        // then
        assertEquals(emptyList<String>(), store.roots)
        assertNull(store.screen("2"))
    }

    @Test
    fun 선언하지않은슬롯으로mount하면_실패하고반영하지않는지() {
        // given
        val store = ChannelStore(receive = {})
        store.send(message("mount", "screenId" to "1", "feature" to "Sample"))

        // when
        val error = assertThrows(IllegalStateException::class.java) {
            store.send(message("mount", "screenId" to "2", "feature" to "Sample", "parentId" to "1", "slot" to "side"))
        }

        // then
        assertEquals("Unknown slot 'side' in Sample", error.message)
        assertNull(store.screen("2"))
    }

    @Test
    fun 액션을보내면_onMain을거쳐receive를부르는지() {
        // given
        val order = mutableListOf<String>()
        val store = ChannelStore(receive = { order += "receive" }, onMain = { block -> order += "onMain"; block() })
        store.send(message("mount", "screenId" to "1", "feature" to "Sample"))

        // when
        store.sample("1")!!.dispatch(SampleViewAction.Refresh)

        // then
        assertEquals(listOf("onMain", "receive"), order)
    }

    @Test
    fun 구독중일때_메시지를반영하면_반영한뒤에알리고내려간화면의render는알리지않는지() {
        // given
        val store = ChannelStore(receive = {})
        val seen = mutableListOf<String?>()
        store.subscribe { seen += store.sample("1")?.state?.title }

        // when
        store.send(message("mount", "screenId" to "1", "feature" to "Sample"))
        store.send(message("render", "screenId" to "1", "state" to state))
        store.send(message("unmount", "screenId" to "1"))
        store.send(message("render", "screenId" to "1", "state" to state))

        // then
        assertEquals(listOf(null, state.getString("title"), null), seen)
    }
    /** 셸 기능 처리 가짜(#45). 부른 인자를 남기고 정해 둔 결과를 돌려준다. */
    private class FakeStorage : SampleStorageShell {
        val saved = mutableListOf<Pair<Tag, String>>()

        override fun load(key: String, reply: (ShellResult<Tag?, SampleShellError>) -> Unit) =
            reply(ShellResult.Failure(SampleShellError.Offline(reason = "airplane")))

        override fun save(tag: Tag, key: String, reply: (ShellResult<Unit, SampleShellError>) -> Unit) {
            saved += tag to key
            reply(ShellResult.Success(Unit))
            reply(ShellResult.Transport("twice"))
        }

        override fun count(reply: (ShellResult<Long, SampleShellError>) -> Unit) = reply(ShellResult.Success(12L))
    }

    @Test
    fun 셸기능처리가있을때_request가오면_인자를넘기고결과를response로한번만돌려주는지() {
        // given
        val received = mutableListOf<JSONObject>()
        val storage = FakeStorage()
        val store = ChannelStore(receive = { received += JSONObject(it) }, shell = ChannelShell(sampleStorage = storage))
        var notified = 0
        store.subscribe { notified++ }
        val tag = JSONObject().put("name", "swift").put("color", 3)

        // when
        store.send(message("request", "requestId" to "r1", "port" to "SampleStorage", "method" to "save", "args" to JSONObject().put("tag", tag).put("key", "pin")))
        store.send(message("request", "requestId" to "r2", "port" to "SampleStorage", "method" to "load", "args" to JSONObject().put("key", "pin")))
        store.send(message("request", "requestId" to "r3", "port" to "SampleStorage", "method" to "count", "args" to JSONObject()))

        // then
        assertEquals(listOf(Tag(name = "swift", color = 3u) to "pin"), storage.saved)
        assertEquals(listOf("r1", "r2", "r3"), received.map { it.getString("requestId") })
        assertEquals(listOf("response"), received.map { it.getString("op") }.distinct())
        val results = received.map { it.getJSONObject("result") }
        assertEquals(listOf("kind"), results[0].keys().asSequence().toList())
        assertEquals("success", results[0].getString("kind"))
        assertEquals("failure", results[1].getString("kind"))
        assertEquals(listOf("offline", "airplane"), results[1].getJSONObject("error").let { listOf(it.getString("kind"), it.getString("reason")) })
        assertEquals(listOf("success", "12"), listOf(results[2].getString("kind"), results[2].getString("value")))
        assertEquals(0, notified)
    }

    @Test
    fun 처리할곳이없거나인자를읽지못할때_request가오면_transport로답하는지() {
        // given
        val received = mutableListOf<JSONObject>()
        val store = ChannelStore(receive = { received += JSONObject(it) }, shell = ChannelShell(sampleStorage = FakeStorage()))
        val bare = ChannelStore(receive = { received += JSONObject(it) })

        // when
        store.send(message("request", "requestId" to "r1", "port" to "SampleStorage", "method" to "save", "args" to JSONObject().put("key", "pin")))
        store.send(message("request", "requestId" to "r2", "port" to "SampleStorage", "method" to "nope", "args" to JSONObject()))
        bare.send(message("request", "requestId" to "r3", "port" to "SampleStorage", "method" to "count", "args" to JSONObject()))

        // then
        assertEquals(listOf("r1", "r2", "r3"), received.map { it.getString("requestId") })
        assertEquals(listOf("transport"), received.map { it.getJSONObject("result").getString("kind") }.distinct())
    }
}
