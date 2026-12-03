import Testing
@testable import RIBsChannel

/// 호스트가 동기로 응답할 때(JS가 render 처리 중 action을 보내는 경우 등) 순서를 보장하는지 확인한다(#44).
@MainActor
private final class ReentrantHost: ChannelHost {
    weak var channel: Channel?
    var log: [String] = []
    /// render를 받는 동안 돌려보낼 메시지.
    var replyDuringRender: String?

    func send(_ message: String) {
        let decoded = try! ChannelMessage.decode(message)
        log.append("send \(decoded.op) begin")
        if case .render = decoded, let reply = replyDuringRender {
            replyDuringRender = nil
            try! channel?.receive(reply)
        }
        log.append("send \(decoded.op) end")
    }
}

private enum Counter: ChannelFeature {
    static let name = "Counter"

    static func encodeState(_ state: Int) -> JSONValue { .number(String(state)) }

    static func decodeAction(_ json: JSONValue) throws -> String {
        guard case .string(let value) = json else { throw DecodeError() }
        return value
    }

    struct DecodeError: Error {}
}

private func action(_ screenId: String, _ value: String) -> String {
    ChannelMessage.action(screenId: screenId, action: .string(value)).encoded()
}

@MainActor
struct ChannelReentrancyTests {
    @Test
    func 피처타입으로화면을만들면_피처이름으로mount하는지() {
        // given
        let host = ReentrantHost()
        let channel = Channel(host: host)

        // when
        let screen = channel.makeScreen(Counter.self)
        screen.mountAtRoot()

        // then
        #expect(screen.feature == "Counter")
        #expect(host.log == ["send mount begin", "send mount end"])
    }

    @Test
    func 렌더를보내는중에액션이오면_렌더가끝난뒤에전달하는지() {
        // given
        let host = ReentrantHost()
        let channel = Channel(host: host)
        host.channel = channel
        let screen = channel.makeScreen(Counter.self)
        screen.mountAtRoot()
        screen.onAction = { host.log.append("action \($0)") }
        host.replyDuringRender = action(screen.id, "tap")

        // when
        screen.render(1)

        // then
        #expect(host.log.suffix(3) == ["send render begin", "send render end", "action tap"])
    }

    @Test
    func 액션을처리하는중에다음액션이오면_앞액션이끝난뒤순서대로처리하는지() throws {
        // given
        let host = ReentrantHost()
        let channel = Channel(host: host)
        let screen = channel.makeScreen(Counter.self)
        screen.mountAtRoot()
        var log: [String] = []
        screen.onAction = { value in
            log.append("\(value) begin")
            if value == "first" {
                try? channel.receive(action(screen.id, "second"))
            }
            log.append("\(value) end")
        }

        // when
        try channel.receive(action(screen.id, "first"))

        // then
        #expect(log == ["first begin", "first end", "second begin", "second end"])
    }

    @Test
    func 큐에있던액션의화면이먼저내려가면_그액션을버리는지() throws {
        // given
        let host = ReentrantHost()
        let channel = Channel(host: host)
        let screen = channel.makeScreen(Counter.self)
        screen.mountAtRoot()
        var delivered: [String] = []
        screen.onAction = { value in
            delivered.append(value)
            if value == "first" {
                try? channel.receive(action(screen.id, "second"))
                screen.setActive(false)
            }
        }

        // when
        try channel.receive(action(screen.id, "first"))

        // then
        #expect(delivered == ["first"])
    }

    @Test
    func 바쁜중에형식이틀린액션이오면_바로오류를던지는지() {
        // given
        let host = ReentrantHost()
        let channel = Channel(host: host)
        let screen = channel.makeScreen(Counter.self)
        screen.mountAtRoot()
        var thrown: ChannelError?
        screen.onAction = { _ in
            do {
                try channel.receive(ChannelMessage.action(screenId: screen.id, action: .number("1")).encoded())
            } catch {
                thrown = error as? ChannelError
            }
        }

        // when
        try? channel.receive(action(screen.id, "first"))

        // then
        #expect(thrown == .invalidAction(screenId: screen.id))
    }
}
