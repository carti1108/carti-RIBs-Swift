package com.carti.ribs.samples.todomodular

import androidx.test.ext.junit.runners.AndroidJUnit4
import com.carti.ribs.samples.todomodular.core.HttpUrlConnectionTransport
import com.carti.ribs.samples.todomodular.generated.HTTPRequest
import com.carti.ribs.samples.todomodular.generated.HTTPRequestMethod
import com.carti.ribs.samples.todomodular.generated.HTTPResponse
import com.carti.ribs.samples.todomodular.generated.HTTPTransportError
import com.carti.ribs.samples.todomodular.generated.ShellResult
import java.net.ServerSocket
import java.util.concurrent.LinkedBlockingQueue
import java.util.concurrent.TimeUnit
import kotlin.concurrent.thread
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith

/** 서버가 받은 요청. 헤더 이름은 소문자로 둔다. */
private data class ReceivedRequest(val method: String, val path: String, val headers: Map<String, String>, val body: String)

/** 요청 줄·헤더·본문(`Content-Length`만큼)을 읽어 두고 `200 {}`로 답하는 테스트 서버. 기기 안에서 돈다. */
private class RecordingServer : AutoCloseable {
    private val socket = ServerSocket(0)
    val received = LinkedBlockingQueue<ReceivedRequest>()
    val baseUrl: String = "http://127.0.0.1:${socket.localPort}/api"

    init {
        thread(isDaemon = true) {
            while (!socket.isClosed) {
                val client = runCatching { socket.accept() }.getOrNull() ?: break
                client.use { received += read(it.getInputStream()).also { _ -> reply(it.getOutputStream()) } }
            }
        }
    }

    private fun read(input: java.io.InputStream): ReceivedRequest {
        val (method, path) = readLine(input).split(" ")
        val headers = generateSequence { readLine(input).takeIf { it.isNotEmpty() } }
            .map { it.split(": ", limit = 2) }
            .associate { (name, value) -> name.lowercase() to value }
        val length = headers["content-length"]?.toInt() ?: 0
        val body = ByteArray(length).also { buffer ->
            var offset = 0
            while (offset < length) offset += input.read(buffer, offset, length - offset)
        }
        return ReceivedRequest(method, path, headers, body.toString(Charsets.UTF_8))
    }

    /** 본문을 바이트 단위로 읽어야 해서 `BufferedReader` 대신 줄을 직접 읽는다. */
    private fun readLine(input: java.io.InputStream): String {
        val bytes = mutableListOf<Byte>()
        while (true) {
            val next = input.read()
            if (next == -1 || next == '\n'.code) break
            if (next != '\r'.code) bytes += next.toByte()
        }
        return bytes.toByteArray().toString(Charsets.UTF_8)
    }

    private fun reply(output: java.io.OutputStream) {
        output.write("HTTP/1.1 200 OK\r\nContent-Type: application/json\r\nContent-Length: 2\r\nConnection: close\r\n\r\n{}".toByteArray())
        output.flush()
    }

    override fun close() = socket.close()
}

/**
 * `HttpUrlConnectionTransport`가 Swift가 넘긴 메서드·헤더·본문을 그대로 보내고 응답을 셸 기능 결과로 돌려주는지 확인한다(ADR-0034, ADR-0043).
 * 결과가 채널을 거쳐 Swift에 닿는 경로는 생성 스토어 테스트(`ChannelStoreTest`)와 Swift 채널 테스트가 본다.
 */
@RunWith(AndroidJUnit4::class)
class HttpUrlConnectionTransportTest {
    private val server = RecordingServer()
    private val transport = HttpUrlConnectionTransport(server.baseUrl)

    @After
    fun close() {
        transport.shutdown()
        server.close()
    }

    private fun send(request: HTTPRequest): Pair<ReceivedRequest, ShellResult<HTTPResponse, HTTPTransportError>> {
        val results = LinkedBlockingQueue<ShellResult<HTTPResponse, HTTPTransportError>>()
        transport.send(request) { results += it }
        val received = server.received.poll(TIMEOUT_SECONDS, TimeUnit.SECONDS)
        assertNotNull("server received no request", received)
        val result = results.poll(TIMEOUT_SECONDS, TimeUnit.SECONDS)
        assertNotNull("transport did not reply", result)
        return received!! to result!!
    }

    @Test
    fun POST요청을보내면_헤더와UTF8본문을보내고응답을성공으로돌려주는지() {
        // given
        val request = HTTPRequest(
            method = HTTPRequestMethod.Post,
            path = "/todos",
            headers = mapOf("Authorization" to "Bearer abc", "Content-Type" to "application/json"),
            body = """{"title":"운동"}""",
        )

        // when
        val (received, result) = send(request)

        // then
        assertEquals("POST", received.method)
        assertEquals("/api/todos", received.path)
        assertEquals("Bearer abc", received.headers["authorization"])
        assertEquals("application/json", received.headers["content-type"])
        assertEquals("""{"title":"운동"}""", received.body)
        assertEquals(ShellResult.Success(HTTPResponse(status = 200, body = "{}".toByteArray().map { it.toUByte() })), result)
    }

    @Test
    fun PATCH요청을보내면_PATCH로보내는지() {
        // given
        val request = HTTPRequest(HTTPRequestMethod.Patch, "/todos/7", mapOf("Content-Type" to "application/json"), """{"done":true}""")

        // when
        val (received, _) = send(request)

        // then
        assertEquals("PATCH", received.method)
        assertEquals("/api/todos/7", received.path)
        assertEquals("""{"done":true}""", received.body)
    }

    @Test
    fun 본문없는DELETE요청을보내면_본문없이보내는지() {
        // given
        val request = HTTPRequest(HTTPRequestMethod.Delete, "/todos/7", mapOf("Authorization" to "Bearer abc"), null)

        // when
        val (received, _) = send(request)

        // then
        assertEquals("DELETE", received.method)
        assertEquals("Bearer abc", received.headers["authorization"])
        assertNull(received.headers["content-length"]?.takeIf { it != "0" })
        assertEquals("", received.body)
    }

    @Test
    fun 서버가닫혀있을때_요청을보내면_unreachable로실패하는지() {
        // given
        server.close()
        val results = LinkedBlockingQueue<ShellResult<HTTPResponse, HTTPTransportError>>()

        // when
        transport.send(HTTPRequest(HTTPRequestMethod.Get, "/todos", emptyMap(), null)) { results += it }

        // then
        assertEquals(ShellResult.Failure(HTTPTransportError.Unreachable), results.poll(TIMEOUT_SECONDS, TimeUnit.SECONDS))
    }

    private companion object {
        const val TIMEOUT_SECONDS = 10L
    }
}
