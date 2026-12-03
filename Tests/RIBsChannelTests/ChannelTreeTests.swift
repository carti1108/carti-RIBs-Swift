import Testing
@testable import RIBsChannel

/// 화면 id 트리(#46): 활성이면서 배치된 화면만 `mount`하고, 부모 아래 `parentId`·`slot`을 채우며,
/// 부모가 내려가면 자식을 먼저 내리는지 확인한다.
@MainActor
private final class TreeHost: ChannelHost {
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

private enum Parent: ChannelFeature {
    static let name = "Parent"
    static func encodeState(_ state: Int) -> JSONValue { .number(String(state)) }
    static func decodeAction(_ json: JSONValue) throws -> String { "" }
}

private enum Child: ChannelFeature {
    static let name = "Child"
    static func encodeState(_ state: Int) -> JSONValue { .number(String(state)) }
    static func decodeAction(_ json: JSONValue) throws -> String {
        guard case .string(let value) = json else { throw DecodeError() }
        return value
    }

    struct DecodeError: Error {}
}

@MainActor
struct ChannelTreeTests {
    @Test
    func 활성이지만배치되지않은화면이있을때_배치하면_그때mount하는지() {
        // given
        let host = TreeHost()
        let channel = Channel(host: host)
        let screen = channel.makeScreen(Parent.self)
        screen.setActive(true)
        let beforePlacement = host.log

        // when
        screen.placeAtRoot()

        // then
        #expect(beforePlacement.isEmpty)
        #expect(host.log == ["mount \(screen.id) Parent - -"])
    }

    @Test
    func 배치됐지만비활성인화면이있을때_활성으로바꾸면_그때mount하는지() {
        // given
        let host = TreeHost()
        let channel = Channel(host: host)
        let screen = channel.makeScreen(Parent.self)
        screen.placeAtRoot()
        let beforeActivation = host.log

        // when
        screen.setActive(true)

        // then
        #expect(beforeActivation.isEmpty)
        #expect(host.log == ["mount \(screen.id) Parent - -"])
    }

    @Test
    func 부모가올라가있을때_자식을슬롯에배치하면_부모id와슬롯을담아mount하는지() {
        // given
        let host = TreeHost()
        let channel = Channel(host: host)
        let parent = channel.makeScreen(Parent.self)
        parent.mountAtRoot()
        let child = channel.makeScreen(Child.self)
        child.setActive(true)

        // when
        child.place(in: parent.id, slot: "list")

        // then
        #expect(host.log.last == "mount \(child.id) Child \(parent.id) list")
    }

    @Test
    func 부모가아직내려가있을때_자식을배치하면_부모가올라간뒤에mount하는지() {
        // given
        let host = TreeHost()
        let channel = Channel(host: host)
        let parent = channel.makeScreen(Parent.self)
        let child = channel.makeScreen(Child.self)
        child.setActive(true)
        child.place(in: parent.id, slot: "list")
        let beforeParent = host.log

        // when
        parent.mountAtRoot()

        // then
        #expect(beforeParent.isEmpty)
        #expect(host.log == ["mount \(parent.id) Parent - -", "mount \(child.id) Child \(parent.id) list"])
    }

    @Test
    func 자식이올라가있을때_부모가내려가면_자식을먼저unmount하고부모를unmount하는지() {
        // given
        let host = TreeHost()
        let channel = Channel(host: host)
        let parent = channel.makeScreen(Parent.self)
        let child = channel.makeScreen(Child.self)
        let grandchild = channel.makeScreen(Child.self)
        parent.mountAtRoot()
        child.setActive(true)
        child.place(in: parent.id, slot: "list")
        grandchild.setActive(true)
        grandchild.place(in: child.id, slot: "inner")
        host.log = []

        // when
        parent.setActive(false)

        // then
        #expect(host.log == ["unmount \(grandchild.id)", "unmount \(child.id)", "unmount \(parent.id)"])
        #expect(!child.isMounted && !grandchild.isMounted)
    }

    @Test
    func 부모가내려가서함께내려간자식이있을때_부모가다시올라가면_자식도다시mount하는지() {
        // given
        let host = TreeHost()
        let channel = Channel(host: host)
        let parent = channel.makeScreen(Parent.self)
        let child = channel.makeScreen(Child.self)
        parent.mountAtRoot()
        child.setActive(true)
        child.place(in: parent.id, slot: "list")
        parent.setActive(false)
        host.log = []

        // when
        parent.setActive(true)

        // then
        #expect(host.log == ["mount \(parent.id) Parent - -", "mount \(child.id) Child \(parent.id) list"])
    }

    @Test
    func 자식이올라가있을때_자식을부모에서빼면_자식만unmount하는지() {
        // given
        let host = TreeHost()
        let channel = Channel(host: host)
        let parent = channel.makeScreen(Parent.self)
        let child = channel.makeScreen(Child.self)
        parent.mountAtRoot()
        child.setActive(true)
        child.place(in: parent.id, slot: "detail")
        host.log = []

        // when
        child.removeFromParent()

        // then
        #expect(host.log == ["unmount \(child.id)"])
        #expect(parent.isMounted)
    }

    @Test
    func 올라간자식이있을때_다른슬롯으로옮기면_unmount뒤에새슬롯으로mount하는지() {
        // given
        let host = TreeHost()
        let channel = Channel(host: host)
        let parent = channel.makeScreen(Parent.self)
        let child = channel.makeScreen(Child.self)
        parent.mountAtRoot()
        child.setActive(true)
        child.place(in: parent.id, slot: "list")
        host.log = []

        // when
        child.place(in: parent.id, slot: "detail")
        child.place(in: parent.id, slot: "detail")

        // then
        #expect(host.log == ["unmount \(child.id)", "mount \(child.id) Child \(parent.id) detail"])
    }

    @Test
    func 올라가기전에render한상태가있을때_mount하면_mount뒤에마지막상태를보내는지() {
        // given
        let host = TreeHost()
        let channel = Channel(host: host)
        let screen = channel.makeScreen(Parent.self)
        screen.setActive(true)
        screen.render(1)
        screen.render(2)

        // when
        screen.placeAtRoot()

        // then
        #expect(host.log == ["mount \(screen.id) Parent - -", "render \(screen.id) 2"])
    }

    @Test
    func 부모와함께내려간자식이있을때_그자식으로온action을_버리는지() throws {
        // given
        let host = TreeHost()
        let channel = Channel(host: host)
        let parent = channel.makeScreen(Parent.self)
        let child = channel.makeScreen(Child.self)
        parent.mountAtRoot()
        child.setActive(true)
        child.place(in: parent.id, slot: "list")
        var received: [String] = []
        child.onAction = { received.append($0) }
        parent.setActive(false)

        // when
        try channel.receive(ChannelMessage.action(screenId: child.id, action: .string("tap")).encoded())

        // then
        #expect(received.isEmpty)
    }
}
