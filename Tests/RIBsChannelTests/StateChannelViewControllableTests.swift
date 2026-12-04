import RIBs
import Testing
@testable import RIBsChannel

@MainActor
private final class LogHost: ChannelHost {
    var log: [String] = []

    func send(_ message: String) {
        switch try! ChannelMessage.decode(message) {
        case let .mount(screenId, feature, parentId, slot):
            log.append("mount \(screenId) \(feature) \(parentId ?? "-") \(slot ?? "-")")
        case let .unmount(screenId):
            log.append("unmount \(screenId)")
        case let other:
            log.append(other.op)
        }
    }
}

private enum Panel: ChannelFeature {
    static let name = "Panel"
    static func encodeState(_ state: Int) -> JSONValue { .number(String(state)) }
    static func decodeAction(_ json: JSONValue) throws -> String {
        guard case .string(let value) = json else { throw DecodeError() }
        return value
    }

    struct DecodeError: Error {}
}

private enum PanelSlot: String {
    case detail
}

@MainActor
struct StateChannelViewControllableTests {
    @Test
    func 액션받기를설정했을때_루트에두고셸이액션을보내면_mount하고액션을넘기는지() throws {
        // given
        let host = LogHost()
        let channel = Channel(host: host)
        let view = StateChannelViewControllable(channelScreen: channel.makeScreen(Panel.self))
        var received: [String] = []
        view.onAction = { received.append($0) }

        // when
        view.placeAtRoot()
        try channel.receive(ChannelMessage.action(screenId: view.channelScreenId, action: .string("tap")).encoded())

        // then
        #expect(host.log.first == "mount \(view.channelScreenId) Panel - -")
        #expect(received == ["tap"])
    }

    @Test
    func 올라가있는화면이있을때_액션받기를지우면_화면을내리는지() {
        // given
        let host = LogHost()
        let channel = Channel(host: host)
        let view = StateChannelViewControllable(channelScreen: channel.makeScreen(Panel.self))
        view.onAction = { _ in }
        view.placeAtRoot()
        host.log = []

        // when
        view.onAction = nil

        // then
        #expect(host.log == ["unmount \(view.channelScreenId)"])
    }

    @Test
    func 부모가올라가있을때_자식을슬롯에보이고숨기면_부모id와슬롯이름으로mount하고unmount하는지() {
        // given
        let host = LogHost()
        let channel = Channel(host: host)
        let parent = SlotChannelViewControllable<Int, String, PanelSlot>(channelScreen: channel.makeScreen(Panel.self))
        parent.onAction = { _ in }
        parent.placeAtRoot()
        let child = StateChannelViewControllable(channelScreen: channel.makeScreen(Panel.self))
        child.onAction = { _ in }
        host.log = []

        // when
        parent.show(child, in: .detail)
        parent.hide(child)

        // then
        #expect(host.log == [
            "mount \(child.channelScreenId) Panel \(parent.channelScreenId) detail",
            "unmount \(child.channelScreenId)",
        ])
    }
}
