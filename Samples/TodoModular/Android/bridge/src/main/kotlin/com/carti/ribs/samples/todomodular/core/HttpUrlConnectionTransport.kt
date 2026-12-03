package com.carti.ribs.samples.todomodular.core

import com.carti.ribs.samples.todomodular.generated.HTTPRequest
import com.carti.ribs.samples.todomodular.generated.HTTPResponse
import com.carti.ribs.samples.todomodular.generated.HTTPTransportError
import com.carti.ribs.samples.todomodular.generated.HTTPTransportShell
import com.carti.ribs.samples.todomodular.generated.ShellResult
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * 공유 코드 `HTTPTransport`의 셸 처리(ADR-0033, ADR-0043). 요청을 `HttpURLConnection`으로 보내 플랫폼의 인증서·프록시 설정을 그대로 쓴다.
 * 요청은 백그라운드에서 보내고 `reply`도 그 스레드에서 부른다. 생성 스토어가 메인 스레드로 넘긴다.
 * Swift가 호출을 취소해도 요청은 끝까지 간다. 늦은 응답은 Swift 채널이 버린다.
 */
class HttpUrlConnectionTransport(
    private val baseUrl: String,
    private val executor: ExecutorService = Executors.newCachedThreadPool(),
) : HTTPTransportShell {
    override fun send(request: HTTPRequest, reply: (ShellResult<HTTPResponse, HTTPTransportError>) -> Unit) {
        executor.submit {
            reply(
                runCatching { send(request) }.fold(
                    onSuccess = { ShellResult.Success(it) },
                    onFailure = { ShellResult.Failure(HTTPTransportError.Unreachable) },
                ),
            )
        }
    }

    fun shutdown() {
        executor.shutdownNow()
    }

    /** 상태 코드가 오류여도 응답으로 돌려준다. 연결하지 못하면 던진다. 본문이 없으면 보내지 않는다(ADR-0034). */
    private fun send(request: HTTPRequest): HTTPResponse {
        val connection = URL(baseUrl + request.path).openConnection() as HttpURLConnection
        try {
            connection.requestMethod = request.method.rawValue
            connection.connectTimeout = TIMEOUT_MILLIS
            connection.readTimeout = TIMEOUT_MILLIS
            request.headers.forEach { (name, value) -> connection.setRequestProperty(name, value) }
            val body = request.body
            if (!body.isNullOrEmpty()) {
                connection.doOutput = true
                connection.outputStream.use { it.write(body.toByteArray(Charsets.UTF_8)) }
            }
            val status = connection.responseCode
            val stream = if (status in 200..299) connection.inputStream else connection.errorStream
            val bytes = stream?.use { it.readBytes() } ?: ByteArray(0)
            return HTTPResponse(status = status, body = bytes.map { it.toUByte() })
        } finally {
            connection.disconnect()
        }
    }

    private companion object {
        const val TIMEOUT_MILLIS = 10_000
    }
}
