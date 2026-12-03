import Testing
@testable import RIBsChannel

@MainActor
private final class FakeChannelHost: ChannelHost {
    private(set) var sent: [String] = []

    func send(_ message: String) {
        sent.append(message)
    }

    var sentMessages: [ChannelMessage] {
        sent.map { try! ChannelMessage.decode($0) }
    }
}

private struct CounterState: Equatable {
    var count: Int
}

private enum CounterAction: Equatable {
    case increment
}

private struct UnknownAction: Error {}

@MainActor
private func makeCounterScreen(on channel: Channel, mounted: Bool = true) -> ChannelScreen<CounterState, CounterAction> {
    let screen: ChannelScreen<CounterState, CounterAction> = channel.makeScreen(
        feature: "Counter",
        encodeState: { .object(["count": .number(String($0.count))]) },
        decodeAction: { json in
            guard json == .object(["kind": .string("increment")]) else { throw UnknownAction() }
            return .increment
        }
    )
    if mounted { screen.mountAtRoot() }
    return screen
}

@MainActor
struct ChannelScreenTests {
    @Test
    func 화면을만들기만하면_아무것도보내지않는지() {
        // given
        let host = FakeChannelHost()

        // when
        _ = makeCounterScreen(on: Channel(host: host), mounted: false)

        // then
        #expect(host.sent.isEmpty)
    }

    @Test
    func 만든화면이있을때_mount하면_mount를보내는지() {
        // given
        let host = FakeChannelHost()
        let screen = makeCounterScreen(on: Channel(host: host), mounted: false)

        // when
        screen.mountAtRoot()
        screen.mountAtRoot()

        // then
        #expect(host.sentMessages == [.mount(screenId: screen.id, feature: "Counter", parentId: nil, slot: nil)])
        #expect(screen.isMounted)
    }

    @Test
    func mount전일때_render하거나action을받으면_무시하는지() throws {
        // given
        let host = FakeChannelHost()
        let channel = Channel(host: host)
        let screen = makeCounterScreen(on: channel, mounted: false)
        var received: [CounterAction] = []
        screen.onAction = { received.append($0) }

        // when
        screen.render(CounterState(count: 1))
        try channel.receive(ChannelMessage.action(screenId: screen.id, action: .object(["kind": .string("increment")])).encoded())

        // then
        #expect(host.sent.isEmpty)
        #expect(received.isEmpty)
    }

    @Test
    func 내렸던화면일때_다시mount하면_같은id로액션을다시받는지() throws {
        // given
        let host = FakeChannelHost()
        let channel = Channel(host: host)
        let screen = makeCounterScreen(on: channel)
        var received: [CounterAction] = []
        screen.onAction = { received.append($0) }
        screen.setActive(false)

        // when
        screen.mountAtRoot()
        try channel.receive(ChannelMessage.action(screenId: screen.id, action: .object(["kind": .string("increment")])).encoded())

        // then
        #expect(host.sentMessages.last == .mount(screenId: screen.id, feature: "Counter", parentId: nil, slot: nil))
        #expect(received == [.increment])
    }

    @Test
    func 화면을두개만들면_서로다른id를받는지() {
        // given
        let channel = Channel(host: FakeChannelHost())

        // when
        let first = makeCounterScreen(on: channel)
        let second = makeCounterScreen(on: channel)

        // then
        #expect(first.id != second.id)
    }

    @Test
    func 화면이있을때_render하면_상태스냅숏을보내는지() {
        // given
        let host = FakeChannelHost()
        let screen = makeCounterScreen(on: Channel(host: host))

        // when
        screen.render(CounterState(count: 3))

        // then
        #expect(host.sentMessages.last == .render(screenId: screen.id, state: .object(["count": .number("3")])))
    }

    @Test
    func 화면이있을때_action메시지를받으면_디코딩한액션을전달하는지() throws {
        // given
        let channel = Channel(host: FakeChannelHost())
        let screen = makeCounterScreen(on: channel)
        var received: [CounterAction] = []
        screen.onAction = { received.append($0) }

        // when
        try channel.receive(ChannelMessage.action(screenId: screen.id, action: .object(["kind": .string("increment")])).encoded())

        // then
        #expect(received == [.increment])
    }

    @Test
    func 화면을내렸을때_unmount를보내고이후action은무시하는지() throws {
        // given
        let host = FakeChannelHost()
        let channel = Channel(host: host)
        let screen = makeCounterScreen(on: channel)
        var received: [CounterAction] = []
        screen.onAction = { received.append($0) }

        // when
        screen.setActive(false)
        try channel.receive(ChannelMessage.action(screenId: screen.id, action: .object(["kind": .string("increment")])).encoded())

        // then
        #expect(host.sentMessages.last == .unmount(screenId: screen.id))
        #expect(received.isEmpty)
    }

    @Test
    func 화면을내린뒤_render하면_아무것도보내지않는지() {
        // given
        let host = FakeChannelHost()
        let screen = makeCounterScreen(on: Channel(host: host))
        screen.setActive(false)
        let sentCount = host.sent.count

        // when
        screen.render(CounterState(count: 1))
        screen.setActive(false)

        // then
        #expect(host.sent.count == sentCount)
    }

    @Test
    func 화면객체가사라졌을때_action을받으면_무시하는지() throws {
        // given
        let channel = Channel(host: FakeChannelHost())
        var screen: ChannelScreen<CounterState, CounterAction>? = makeCounterScreen(on: channel)
        let id = screen!.id
        screen = nil

        // when / then
        try channel.receive(ChannelMessage.action(screenId: id, action: .object(["kind": .string("increment")])).encoded())
    }

    @Test
    func 액션을디코딩할수없을때_receive하면_화면id를담은오류인지() {
        // given
        let channel = Channel(host: FakeChannelHost())
        let screen = makeCounterScreen(on: channel)

        // when / then
        #expect(throws: ChannelError.invalidAction(screenId: screen.id)) {
            try channel.receive(ChannelMessage.action(screenId: screen.id, action: .object(["kind": .string("nope")])).encoded())
        }
    }

    @Test
    func 잘못된JSON을받으면_형식오류인지() {
        // given
        let channel = Channel(host: FakeChannelHost())

        // when / then
        #expect(throws: ChannelError.malformed(.invalidJSON)) {
            try channel.receive("{")
        }
    }

    @Test
    func 코어가보내는op를받으면_방향오류인지() {
        // given
        let channel = Channel(host: FakeChannelHost())

        // when / then
        #expect(throws: ChannelError.unexpectedOp("render")) {
            try channel.receive(ChannelMessage.render(screenId: "1", state: .null).encoded())
        }
    }

    @Test
    func 모르는요청id의response를받으면_무시하는지() throws {
        // given
        let channel = Channel(host: FakeChannelHost())

        // when / then
        try channel.receive(ChannelMessage.response(requestId: "r9", result: .null).encoded())
    }
}
