/// 셸 기능 프로토콜에 붙이는 표시. bridge-gen이 이 프로토콜을 따르는 프로토콜마다 채널 프록시와
/// TS·Kotlin 셸 처리 인터페이스를 만든다(ADR-0043). 같은 언어 셸(iOS·macOS)은 프로토콜을 직접 구현한다.
public protocol ShellProvided {}

/// 셸 기능 메서드가 던지는 오류 타입이 따르는 프로토콜. 채널 프록시는 셸이 만든 오류 말고도
/// 전송 실패와 취소를 이 타입으로 바꿔 던진다.
public protocol ShellCallError: Error {
    /// 셸이 `transport`로 답했거나, 결과를 읽을 수 없었다.
    static func transport(_ message: String) -> Self
    /// 호출한 Task가 취소됐다.
    static var cancelled: Self { get }
}

/// 셸 기능 호출 하나의 결과. `response.result`의 세 case에 코어 쪽 취소를 더했다.
public enum ShellCallResult: Equatable, Sendable {
    /// 반환 값의 wire. 반환 타입이 없으면 nil이다.
    case success(JSONValue?)
    /// 셸 기능이 선언한 오류 값의 wire.
    case failure(JSONValue)
    /// 셸이 응답을 만들지 못했거나 결과 형식이 틀렸다.
    case transport(String)
    case cancelled

    /// `response.result`를 읽는다. 형식이 틀리면 `transport`다.
    init(wire result: JSONValue) {
        guard case .object(let map) = result, case .string(let kind)? = map["kind"] else {
            self = .transport("malformed shell result: expected {\"kind\": …}")
            return
        }
        switch (kind, map["value"], map["error"], map["message"]) {
        case ("success", let value, _, _):
            self = .success(value == .null ? nil : value)
        case ("failure", _, let error?, _):
            self = .failure(error)
        case ("transport", _, _, .string(let message)?):
            self = .transport(message)
        default:
            self = .transport("malformed shell result: kind '\(kind)'")
        }
    }
}

extension Channel {
    /// 셸 기능을 부른다. `request`를 보내고 같은 요청 id의 `response`를 기다린다.
    ///
    /// 호출한 Task가 취소되면 그 자리에서 `cancelled`로 끝내고, 늦게 온 응답은 버린다. 셸에 취소를 알리지 않는다.
    /// 코어는 시간 제한을 두지 않는다. 셸이 플랫폼의 시간 제한을 넘기면 `transport`로 답한다(ADR-0043).
    public func call(port: String, method: String, args: JSONValue) async -> ShellCallResult {
        guard !Task.isCancelled else { return .cancelled }
        let requestId = "r\(nextRequestNumber)"
        nextRequestNumber += 1
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled else {
                    continuation.resume(returning: .cancelled)
                    return
                }
                pendingCalls[requestId] = continuation
                host.send(ChannelMessage.request(requestId: requestId, port: port, method: method, args: args).encoded())
            }
        } onCancel: {
            Task { @MainActor in self.completeCall(requestId: requestId, result: .cancelled) }
        }
    }

    /// 기다리던 호출을 끝낸다. 이미 끝났거나 모르는 요청 id면 버린다.
    func completeCall(requestId: String, result: ShellCallResult) {
        pendingCalls.removeValue(forKey: requestId)?.resume(returning: result)
    }
}
