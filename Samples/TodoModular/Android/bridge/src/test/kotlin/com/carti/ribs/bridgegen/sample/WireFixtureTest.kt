package com.carti.ribs.bridgegen.sample

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File
import java.math.BigDecimal

/**
 * `Fixtures/wire`(#43)를 테스트용 계약의 Kotlin 생성물(`Tests/BridgeGenFixtures/Snapshots/BridgeModels.kt`)로 읽는다.
 * Swift(`BridgeGenRoundTripTests`)·TS(`Web/wire-test`)와 같은 파일을 쓴다.
 */
class WireFixtureTest {
    private val root = File(checkNotNull(System.getProperty("wireFixtures")) { "wireFixtures system property is not set" })

    private fun read(path: String): String = File(root, path).readText()

    private fun JSONArray.objects(): List<JSONObject> = List(length()) { getJSONObject(it) }

    /**
     * 키 순서·숫자 표기(`0.5`·`0.50`, `Int`·`Long`)를 무시하고 비교할 수 있게 바꾼다.
     * 컴파일 클래스패스의 `org.json`이 Android 스텁이라 `JSONObject.similar`를 쓸 수 없다.
     */
    private fun canonical(value: Any?): Any? = when (value) {
        null, JSONObject.NULL -> null
        is JSONObject -> value.keys().asSequence().sorted().associateWith { canonical(value.get(it)) }
        is JSONArray -> List(value.length()) { canonical(value.get(it)) }
        is Number -> BigDecimal(value.toString()).stripTrailingZeros()
        else -> value
    }

    @Test
    fun 상태픽스처일때_디코딩후다시인코딩하면_원본과같은지() {
        // given
        val fixture = JSONObject(read("values/SampleViewState.json"))

        // when
        val reencoded = SampleViewState.fromJson(fixture).toJson()

        // then
        assertEquals(canonical(fixture), canonical(reencoded))
    }

    @Test
    fun 액션픽스처일때_디코딩후다시인코딩하면_원본과같은지() {
        // given
        val fixtures = JSONArray(read("values/SampleViewAction.json")).objects()

        // when
        val reencoded = fixtures.map { SampleViewAction.fromJson(it).toJson() }

        // then
        assertEquals(fixtures.map(::canonical), reencoded.map(::canonical))
    }

    @Test
    fun 손실변환픽스처일때_디코딩하면_모두실패하는지() {
        // given
        val fixtures = JSONArray(read("invalid/SampleViewAction.json")).objects()

        // when
        val accepted = fixtures.filter { fixture -> runCatching { SampleViewAction.fromJson(fixture) }.isSuccess }

        // then
        assertEquals(emptyList<Any?>(), accepted.map(::canonical))
    }

    @Test
    fun envelope픽스처일때_읽으면_버전1과알려진op인지() {
        // given
        val ops = listOf("mount", "render", "unmount", "request", "action", "response")

        // when
        val messages = ops.map { JSONObject(read("envelopes/$it.json")) }

        // then
        messages.zip(ops).forEach { (message, op) ->
            assertEquals(1, message.getInt("v"))
            assertEquals(op, message.getString("op"))
        }
    }
}
