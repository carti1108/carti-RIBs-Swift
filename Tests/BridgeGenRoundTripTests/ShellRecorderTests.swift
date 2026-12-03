import BridgeGenSampleInterface
import Testing

/// 생성된 셸 기능 기록기(`SampleStorageRecorder`)가 호출을 모으고 테스트가 넣은 응답을 돌려주는지 확인한다(#53, ADR-0044).
@MainActor
struct ShellRecorderTests {
    private let recorder = SampleStorageRecorder()

    /// 메인 액터에 쌓인 Task가 다음 대기 지점까지 돌도록 양보한다.
    private func runCurrent() async {
        for _ in 0..<20 { await Task.yield() }
    }

    @Test func 메서드를여러번부르면_인자와함께나간순서대로기록하는지() async {
        // given
        let first = Task { try await recorder.load(key: "pin") }
        await runCurrent()
        let second = Task { try await recorder.save(Tag(name: "swift", color: 3), under: "pin") }
        await runCurrent()

        // when
        let calls = recorder.calls

        // then
        #expect(calls.count == 2)
        guard case .load(let key, _) = calls[0], case .save(let tag, let savedKey, _) = calls[1] else {
            Issue.record("unexpected calls \(calls)")
            return
        }
        #expect(key == "pin")
        #expect(tag == Tag(name: "swift", color: 3))
        #expect(savedKey == "pin")
        #expect(recorder.pendingCalls.count == 2)
        first.cancel()
        second.cancel()
    }

    @Test func 기다리는호출이있을때_성공응답을넣으면_값을돌려받고대기에서빠지는지() async throws {
        // given
        let load = Task { try await recorder.load(key: "pin") }
        let save = Task { try await recorder.save(Tag(name: "a", color: 1), under: "k") }
        await runCurrent()
        guard case .load(_, let loadReply) = recorder.calls[0], case .save(_, _, let saveReply) = recorder.calls[1] else {
            Issue.record("unexpected calls \(recorder.calls)")
            return
        }

        // when
        loadReply.succeed(Tag(name: "swift", color: 3))
        saveReply.succeed()

        // then
        #expect(try await load.value == Tag(name: "swift", color: 3))
        try await save.value
        #expect(recorder.pendingCalls.isEmpty)
        #expect(!loadReply.isPending)
        #expect(!loadReply.wasCancelled)
    }

    @Test(arguments: [
        (SampleShellError.denied, SampleShellError.denied),
        (.offline(reason: "airplane"), .offline(reason: "airplane")),
    ])
    func 기다리는호출이있을때_오류를넣으면_그오류를던지는지(error: SampleShellError, expected: SampleShellError) async {
        // given
        let count = Task { try await recorder.count() }
        await runCurrent()
        guard case .count(let reply) = recorder.calls.first else {
            Issue.record("unexpected calls \(recorder.calls)")
            return
        }

        // when
        reply.fail(error)

        // then
        await #expect(throws: expected) { try await count.value }
    }

    @Test func 기다리는호출이있을때_전송오류를넣으면_오류타입의transport로던지는지() async {
        // given
        let count = Task { try await recorder.count() }
        await runCurrent()
        guard case .count(let reply) = recorder.calls.first else {
            Issue.record("unexpected calls \(recorder.calls)")
            return
        }

        // when
        reply.failTransport("timeout")

        // then
        await #expect(throws: SampleShellError.offline(reason: "timeout")) { try await count.value }
    }

    @Test func 기다리는호출이있을때_Task를취소하면_cancelled를던지고늦은응답은버리는지() async {
        // given
        let count = Task { try await recorder.count() }
        await runCurrent()
        guard case .count(let reply) = recorder.calls.first else {
            Issue.record("unexpected calls \(recorder.calls)")
            return
        }

        // when
        count.cancel()
        await runCurrent()
        reply.succeed(12)

        // then
        await #expect(throws: SampleShellError.cancelled) { try await count.value }
        #expect(reply.wasCancelled)
        #expect(recorder.pendingCalls.isEmpty)
    }

    @Test func 이미취소된Task에서부르면_기록하지않고cancelled를던지는지() async {
        // given
        let count = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await recorder.count()
        }

        // when
        let result = await count.result

        // then
        #expect(throws: SampleShellError.cancelled) { try result.get() }
        #expect(recorder.calls.isEmpty)
    }
}
