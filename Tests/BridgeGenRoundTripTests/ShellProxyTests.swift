import BridgeGenSampleInterface
import RIBsChannel
import Testing

/// 생성된 셸 기능 프록시(`SampleStorageChannelProxy`)가 요청을 만들고 결과를 값과 오류로 바꾸는지 확인한다(#45, ADR-0043).
@MainActor
private final class FakeCall {
    var requests: [(port: String, method: String, args: JSONValue)] = []
    var result: ShellCallResult = .success(nil)

    func proxy() -> SampleStorageChannelProxy {
        SampleStorageChannelProxy { [unowned self] port, method, args in
            requests.append((port, method, args))
            return result
        }
    }
}

@MainActor
struct ShellProxyTests {
    private let fake = FakeCall()

    @Test func 인자가있는메서드를부르면_인자이름을키로request를만드는지() async throws {
        // given
        let proxy = fake.proxy()

        // when
        try await proxy.save(Tag(name: "swift", color: 3), under: "pin")

        // then
        #expect(fake.requests.count == 1)
        #expect(fake.requests.first?.port == "SampleStorage")
        #expect(fake.requests.first?.method == "save")
        #expect(fake.requests.first?.args == .object([
            "tag": .object(["name": .string("swift"), "color": .number("3")]),
            "key": .string("pin"),
        ]))
    }

    @Test func 성공값이오면_반환타입으로디코딩하는지() async throws {
        // given
        fake.result = .success(.object(["name": .string("swift"), "color": .number("3")]))
        let proxy = fake.proxy()

        // when
        let tag = try await proxy.load(key: "pin")

        // then
        #expect(tag == Tag(name: "swift", color: 3))
    }

    @Test func 성공값이null이면_옵셔널반환이nil인지() async throws {
        // given
        fake.result = .success(nil)
        let proxy = fake.proxy()

        // when
        let tag = try await proxy.load(key: "pin")

        // then
        #expect(tag == nil)
    }

    @Test(arguments: [
        (ShellCallResult.failure(.object(["kind": .string("denied")])), SampleShellError.denied),
        (.failure(.object(["kind": .string("offline"), "reason": .string("airplane")])), .offline(reason: "airplane")),
        (.transport("socket closed"), .offline(reason: "socket closed")),
        (.cancelled, .cancelled),
    ])
    func 실패결과가오면_오류타입으로던지는지(result: ShellCallResult, expected: SampleShellError) async {
        // given
        fake.result = result
        let proxy = fake.proxy()

        // when / then
        await #expect(throws: expected) {
            try await proxy.count()
        }
    }

    @Test(arguments: [
        ShellCallResult.failure(.string("denied")),
        .success(.number("12")),
    ])
    func 결과를디코딩할수없으면_transport로던지는지(result: ShellCallResult) async {
        // given
        fake.result = result
        let proxy = fake.proxy()

        // when
        do {
            _ = try await proxy.count()
            Issue.record("expected error")
        } catch {
            // then
            guard case .offline(let reason) = error else {
                Issue.record("expected transport error, got \(error)")
                return
            }
            #expect(reason.hasPrefix("undecodable shell"))
        }
    }
}
