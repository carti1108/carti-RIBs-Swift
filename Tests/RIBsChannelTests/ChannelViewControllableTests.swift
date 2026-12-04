import RIBs
import Testing
@testable import RIBsChannel

@MainActor
private final class RecordingHost: ChannelHost {
    var log: [String] = []

    func send(_ message: String) {
        switch try! ChannelMessage.decode(message) {
        case let .mount(screenId, feature, parentId, slot):
            log.append("mount \(screenId) \(feature) \(parentId ?? "-") \(slot ?? "-")")
        case let .render(screenId, state):
            log.append("render \(screenId) \(state.serialized)")
        case let .unmount(screenId):
            log.append("unmount \(screenId)")
        case let other:
            log.append(other.op)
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

/// 피처 화면처럼 `handle(_:)`을 오버라이드해 받은 액션을 모은다.
@MainActor
private final class CounterScreen: ChannelViewControllable<Int, String> {
    var handled: [String] = []

    override func handle(_ action: String) { handled.append(action) }
}

@MainActor
struct ChannelViewControllableTests {
    @Test
    func 활성이고배치된화면이있을때_호스트가액션을보내면_오버라이드한handle로넘기는지() throws {
        // given
        let channel = Channel(host: RecordingHost())
        let screen = CounterScreen(channelScreen: channel.makeScreen(Counter.self))
        screen.setActive(true)
        screen.placeAtRoot()

        // when
        try channel.receive(ChannelMessage.action(screenId: screen.channelScreenId, action: .string("tap")).encoded())

        // then
        #expect(screen.handled == ["tap"])
    }

    @Test
    func 부모화면이올라가있을때_자식을부모슬롯에두고render하면_부모id로mount한뒤상태를보내는지() {
        // given
        let host = RecordingHost()
        let channel = Channel(host: host)
        let parent = CounterScreen(channelScreen: channel.makeScreen(Counter.self))
        parent.setActive(true)
        parent.placeAtRoot()
        let child = CounterScreen(channelScreen: channel.makeScreen(Counter.self))
        child.setActive(true)
        host.log = []

        // when
        child.place(in: parent.channelScreenId, slot: "detail")
        child.render(3)

        // then
        #expect(host.log == [
            "mount \(child.channelScreenId) Counter \(parent.channelScreenId) detail",
            "render \(child.channelScreenId) 3",
        ])
    }

    @Test
    func 자식이올라가있을때_부모에서떼면_unmount하는지() {
        // given
        let host = RecordingHost()
        let channel = Channel(host: host)
        let screen = CounterScreen(channelScreen: channel.makeScreen(Counter.self))
        screen.setActive(true)
        screen.placeAtRoot()
        host.log = []

        // when
        screen.removeFromParent()

        // then
        #expect(host.log == ["unmount \(screen.channelScreenId)"])
    }

    @Test
    func 채널화면을ViewControllable로받았을때_channelPlaced로바꾸면_같은화면인지() {
        // given
        let channel = Channel(host: RecordingHost())
        let screen = CounterScreen(channelScreen: channel.makeScreen(Counter.self))
        let view: any ViewControllable = screen

        // when
        let placed = view.channelPlaced

        // then
        #expect(placed === screen)
    }
}
