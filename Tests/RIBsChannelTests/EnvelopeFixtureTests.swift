#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif
@testable import RIBsChannel
import Testing

/// `Fixtures/wire/envelopes`의 메시지를 읽고 다시 쓰면 같은 JSON 값인지 확인한다(#43). TS·Kotlin도 같은 파일을 쓴다.
struct EnvelopeFixtureTests {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/wire/envelopes")

    @Test(arguments: ["mount", "render", "unmount", "request", "action", "response"])
    func envelope픽스처일때_디코딩후다시인코딩하면_원본과같은지(name: String) throws {
        // given
        let text = try String(contentsOf: Self.root.appendingPathComponent("\(name).json"), encoding: .utf8)

        // when
        let message = try ChannelMessage.decode(text)

        // then
        #expect(message.op == name)
        #expect(try JSONValue.parse(message.encoded()) == JSONValue.parse(text))
    }
}
