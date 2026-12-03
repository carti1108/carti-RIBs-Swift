import Testing
@testable import RIBsChannel

/// 셸 기능 호출이 `request`를 보내고 `response`와 짝을 맞추는지 확인한다(#45, ADR-0043).
@MainActor
private final class RecordingHost: ChannelHost {
    var sent: [ChannelMessage] = []

    func send(_ message: String) {
        sent.append(try! ChannelMessage.decode(message))
    }
}

/// 메인 액터에 쌓인 작업이 돌 기회를 준다.
@MainActor
private func settle() async {
    for _ in 0..<10 { await Task.yield() }
}

@MainActor
struct ShellCallTests {
    private let host = RecordingHost()
    private let channel: Channel

    init() {
        channel = Channel(host: host)
    }

    private func respond(_ requestId: String, _ resultJSON: String) throws {
        try channel.receive(#"{"v":1,"op":"response","requestId":"\#(requestId)","result":\#(resultJSON)}"#)
    }

    private func startCall() -> Task<ShellCallResult, Never> {
        Task { await channel.call(port: "HTTPTransport", method: "send", args: .object(["path": .string("/todos")])) }
    }

    @Test func 셸기능을부르면_request를보내는지() async {
        // given / when
        let task = startCall()
        await settle()

        // then
        #expect(host.sent == [.request(requestId: "r1", port: "HTTPTransport", method: "send", args: .object(["path": .string("/todos")]))])
        task.cancel()
    }

    @Test func 두번부르면_요청id가달라지는지() async {
        // given / when
        let first = startCall()
        let second = startCall()
        await settle()

        // then
        let ids = host.sent.compactMap { message -> String? in
            guard case let .request(requestId, _, _, _) = message else { return nil }
            return requestId
        }
        #expect(ids == ["r1", "r2"])
        first.cancel()
        second.cancel()
    }

    @Test(arguments: [
        (#"{"kind":"success","value":{"status":200}}"#, ShellCallResult.success(.object(["status": .number("200")]))),
        (#"{"kind":"success"}"#, .success(nil)),
        (#"{"kind":"failure","error":{"kind":"denied"}}"#, .failure(.object(["kind": .string("denied")]))),
        (#"{"kind":"transport","message":"offline"}"#, .transport("offline")),
    ])
    func 요청을보냈을때_응답이오면_결과로돌려주는지(resultJSON: String, expected: ShellCallResult) async throws {
        // given
        let task = startCall()
        await settle()

        // when
        try respond("r1", resultJSON)

        // then
        #expect(await task.value == expected)
    }

    @Test(arguments: [
        #"{"kind":"unknown"}"#,
        #"{"kind":"failure"}"#,
        #"{"kind":"transport"}"#,
        #""success""#,
    ])
    func 요청을보냈을때_결과형식이틀리면_transport인지(resultJSON: String) async throws {
        // given
        let task = startCall()
        await settle()

        // when
        try respond("r1", resultJSON)

        // then
        guard case .transport = await task.value else {
            Issue.record("expected transport for \(resultJSON)")
            return
        }
    }

    @Test func 요청을보냈을때_호출을취소하면_cancelled이고늦은응답은버리는지() async throws {
        // given
        let task = startCall()
        await settle()

        // when
        task.cancel()
        let result = await task.value
        try respond("r1", #"{"kind":"success"}"#)

        // then
        #expect(result == .cancelled)
    }

    @Test func 이미취소된Task일때_부르면_request를보내지않고cancelled인지() async {
        // given
        let task = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return await channel.call(port: "HTTPTransport", method: "send", args: .object([:]))
        }

        // when
        let result = await task.value

        // then
        #expect(result == .cancelled)
        #expect(host.sent.isEmpty)
    }

    @Test func 모르는요청id의응답이오면_오류없이버리는지() throws {
        // given / when / then
        try respond("r9", #"{"kind":"success"}"#)
    }
}
