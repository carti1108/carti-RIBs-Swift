import Testing
@testable import RIBsChannel

/// 액션 하나를 처리하는 동안 생긴 render를 화면마다 마지막 상태 하나로 합치는지 확인한다(#54).
@MainActor
private final class RecordingHost: ChannelHost {
    weak var channel: Channel?
    var log: [String] = []
    /// 첫 render를 받는 동안 돌려보낼 메시지.
    var replyDuringRender: String?

    func send(_ message: String) {
        let decoded = try! ChannelMessage.decode(message)
        switch decoded {
        case let .render(screenId, state):
            log.append("render \(screenId) \(state.serialized)")
            if let reply = replyDuringRender {
                replyDuringRender = nil
                try! channel?.receive(reply)
            }
        case let .mount(screenId, _, _, _):
            log.append("mount \(screenId)")
        case let .unmount(screenId):
            log.append("unmount \(screenId)")
        default:
            log.append(decoded.op)
        }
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
struct ChannelRenderCoalescingTests {
    @Test
    func 한액션에서상태가세번바뀌면_render를마지막상태로한번보내는지() throws {
        // given
        let host = RecordingHost()
        let channel = Channel(host: host)
        let screen = channel.makeScreen(Counter.self)
        screen.mountAtRoot()
        screen.onAction = { _ in
            screen.render(1)
            screen.render(2)
            screen.render(3)
        }

        // when
        try channel.receive(action(screen.id, "tap"))

        // then
        #expect(host.log == ["mount \(screen.id)", "render \(screen.id) 3"])
    }

    @Test
    func 액션밖에서render하면_바로보내는지() {
        // given
        let host = RecordingHost()
        let channel = Channel(host: host)
        let screen = channel.makeScreen(Counter.self)
        screen.mountAtRoot()

        // when
        screen.render(1)
        screen.render(2)

        // then
        #expect(host.log == ["mount \(screen.id)", "render \(screen.id) 1", "render \(screen.id) 2"])
    }

    @Test
    func 액션처리중render한화면이내려가면_대기중인render를버리는지() throws {
        // given
        let host = RecordingHost()
        let channel = Channel(host: host)
        let screen = channel.makeScreen(Counter.self)
        screen.mountAtRoot()
        screen.onAction = { _ in
            screen.render(1)
            screen.setActive(false)
        }

        // when
        try channel.receive(action(screen.id, "close"))

        // then
        #expect(host.log == ["mount \(screen.id)", "unmount \(screen.id)"])
    }

    @Test
    func 액션처리중화면을내렸다다시올리면_다시올린뒤의상태만mount뒤에보내는지() throws {
        // given
        let host = RecordingHost()
        let channel = Channel(host: host)
        let screen = channel.makeScreen(Counter.self)
        screen.mountAtRoot()
        screen.onAction = { _ in
            screen.render(1)
            screen.setActive(false)
            screen.mountAtRoot()
            screen.render(2)
        }

        // when
        try channel.receive(action(screen.id, "reopen"))

        // then
        #expect(host.log == [
            "mount \(screen.id)", "unmount \(screen.id)", "mount \(screen.id)", "render \(screen.id) 2",
        ])
    }

    @Test
    func 액션처리중새화면이올라와render하면_mount뒤에render를보내는지() throws {
        // given
        let host = RecordingHost()
        let channel = Channel(host: host)
        let parent = channel.makeScreen(Counter.self)
        let child = channel.makeScreen(Counter.self)
        parent.mountAtRoot()
        parent.onAction = { _ in
            parent.render(1)
            child.mountAtRoot()
            child.render(10)
            parent.render(2)
        }

        // when
        try channel.receive(action(parent.id, "open"))

        // then
        #expect(host.log == [
            "mount \(parent.id)", "mount \(child.id)", "render \(parent.id) 2", "render \(child.id) 10",
        ])
    }

    @Test
    func render를보내는중에온액션이상태를바꾸면_그액션이끝난뒤한번더보내는지() throws {
        // given
        let host = RecordingHost()
        let channel = Channel(host: host)
        host.channel = channel
        let screen = channel.makeScreen(Counter.self)
        screen.mountAtRoot()
        screen.onAction = { value in
            if value == "first" {
                screen.render(1)
            } else {
                screen.render(2)
                screen.render(3)
            }
        }
        host.replyDuringRender = action(screen.id, "second")

        // when
        try channel.receive(action(screen.id, "first"))

        // then
        #expect(host.log == ["mount \(screen.id)", "render \(screen.id) 1", "render \(screen.id) 3"])
    }
}
