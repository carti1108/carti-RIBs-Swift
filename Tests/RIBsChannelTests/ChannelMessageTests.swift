import Testing
@testable import RIBsChannel

struct ChannelMessageTests {
    static let allKinds: [ChannelMessage] = [
        .mount(screenId: "1", feature: "LoggedOut", parentId: nil, slot: nil),
        .mount(screenId: "2", feature: "TodoList", parentId: "1", slot: "content"),
        .render(screenId: "1", state: .object(["isLoading": .bool(true), "errorMessage": .null])),
        .unmount(screenId: "1"),
        .request(requestId: "r1", port: "HTTPTransport", method: "send", args: .object(["url": .string("https://example.com")])),
        .action(screenId: "1", action: .object(["kind": .string("loginTapped"), "rawName": .string("kim")])),
        .response(requestId: "r1", result: .object(["kind": .string("transport"), "message": .string("offline")])),
    ]

    @Test(arguments: allKinds)
    func 메시지를_인코딩후디코딩하면_같은메시지인지(message: ChannelMessage) throws {
        // when
        let decoded = try ChannelMessage.decode(message.encoded())

        // then
        #expect(decoded == message)
    }

    @Test
    func 선택필드가없는mount를_인코딩하면_v와op를먼저쓰고선택필드는빼는지() {
        // given
        let message = ChannelMessage.mount(screenId: "1", feature: "LoggedOut", parentId: nil, slot: nil)

        // when
        let text = message.encoded()

        // then
        #expect(text == #"{"v":1,"op":"mount","screenId":"1","feature":"LoggedOut"}"#)
    }

    @Test
    func 선택필드가null인mount를_디코딩하면_없는것으로보는지() throws {
        // when
        let message = try ChannelMessage.decode(#"{"v":1,"op":"mount","screenId":"1","feature":"A","parentId":null,"slot":null}"#)

        // then
        #expect(message == .mount(screenId: "1", feature: "A", parentId: nil, slot: nil))
    }

    @Test
    func 모르는필드가있는메시지를_디코딩하면_무시하는지() throws {
        // when
        let message = try ChannelMessage.decode(#"{"v":1,"op":"unmount","screenId":"1","extra":true}"#)

        // then
        #expect(message == .unmount(screenId: "1"))
    }

    @Test(arguments: [
        ("not json", ChannelMessageError.invalidJSON),
        ("[1]", .expectedObject),
        (#"{"op":"unmount","screenId":"1"}"#, .unsupportedVersion(nil)),
        (#"{"v":2,"op":"unmount","screenId":"1"}"#, .unsupportedVersion("2")),
        (#"{"v":1,"op":"explode"}"#, .unknownOp("explode")),
        (#"{"v":1}"#, .missingField("op")),
        (#"{"v":1,"op":"action","screenId":"1"}"#, .missingField("action")),
        (#"{"v":1,"op":"render","screenId":7,"state":{}}"#, .missingField("screenId")),
    ])
    func 잘못된메시지일때_디코딩하면_이유를담은오류인지(text: String, expected: ChannelMessageError) {
        // when / then
        #expect(throws: expected) {
            try ChannelMessage.decode(text)
        }
    }
}
