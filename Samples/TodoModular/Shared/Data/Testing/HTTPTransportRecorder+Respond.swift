import NetworkInfrastructure
import Testing

/// 생성된 기록기 위에 전송 테스트가 자주 쓰는 짧은 표현을 둔다.
extension HTTPTransportRecorder {
    /// 나간 순서대로 모든 요청.
    public var requests: [HTTPRequest] {
        calls.map { call in
            switch call {
            case .send(let request, _): request
            }
        }
    }

    /// 아직 끝나지 않은 요청 가운데 가장 먼저 나간 것에 응답한다.
    public func respond(_ result: Result<HTTPResponse, HTTPTransportError>) {
        guard case .send(_, let reply)? = pendingCalls.first else {
            Issue.record("응답할 요청이 없다")
            return
        }
        switch result {
        case .success(let response): reply.succeed(response)
        case .failure(let error): reply.fail(error)
        }
    }

    public func respond(status: Int = 200, json: String) {
        respond(.success(HTTPResponse(status: status, body: Array(json.utf8))))
    }
}
