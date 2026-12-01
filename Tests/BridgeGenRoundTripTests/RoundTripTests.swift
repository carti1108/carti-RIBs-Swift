#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif
import BridgeGenSampleInterface
import RIBsChannel
import Testing

/// 생성된 Swift 코덱(`Generated/BridgeCodec.swift`)을 실제로 컴파일해 wire v1 형태를 확인한다(#42, #43).
struct RoundTripTests {
    private let id = UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF")!

    private func state(
        tiny: Int8 = -8,
        createdAt: Date = Date(timeIntervalSince1970: 1_700_000_000.123),
        badge: Badge = .label(text: "새 글", until: nil)
    ) -> SampleViewState {
        // `Fixtures/wire/values/SampleViewState.json`과 같은 값이다.
        SampleViewState(
            tiny: tiny, small: -300, medium: 70_000, big: 9_000_000_000, plain: 42,
            ubyte: 255, ushort: 65_535, uint: 4_000_000_000, ratio: 0.5, score: 1.25,
            flag: true, title: "줄\n바꿈 \"따옴표\"", createdAt: createdAt,
            link: URL(string: "https://example.com/a?b=1")!, id: id, blob: Data([0, 1, 2, 250]),
            tags: [Tag(name: "swift", color: 3)], labels: ["b", "c", "a"], counts: ["b": 2, "a": 1],
            nested: ["x": [Tag(name: "t", color: 0), nil]], optionalLink: nil,
            priority: .normal, channel: .push, mood: .busy, badge: badge, history: [.none, .count(3)],
            huge: .max, amount: Decimal(string: "12345678901234567890.123")!,
            byChannel: [.email: 1, .push: 2], byPriority: [.low: "low", .high: "high"],
            byId: [9_000_000_000: Tag(name: "swift", color: 3), -1: Tag(name: "neg", color: 9)]
        )
    }

    @Test func 모든지원타입을담은상태가있을때_인코딩하면_공용픽스처와같은지() throws {
        // given
        let expected = try WireFixture.value("values/SampleViewState.json")

        // when
        let json = encodeSampleViewState(state())

        // then
        #expect(json == expected)
    }

    @Test func 상태픽스처가있을때_디코딩하면_같은상태인지() throws {
        // given
        let fixture = try WireFixture.value("values/SampleViewState.json")

        // when
        let decoded = try decodeSampleViewState(fixture)

        // then
        #expect(decoded == state())
    }

    @Test func 액션픽스처가있을때_디코딩후다시인코딩하면_원본과같은지() throws {
        // given
        guard case .array(let actions) = try WireFixture.value("values/SampleViewAction.json") else {
            Issue.record("SampleViewAction.json must be an array")
            return
        }

        // when
        let reencoded = try actions.map { encodeSampleViewAction(try decodeSampleViewAction($0)) }

        // then
        #expect(reencoded == actions)
    }

    @Test func 손실변환픽스처가있을때_디코딩하면_모두실패하는지() throws {
        // given
        guard case .array(let actions) = try WireFixture.value("invalid/SampleViewAction.json") else {
            Issue.record("invalid/SampleViewAction.json must be an array")
            return
        }

        // when
        let decodedCount = actions.filter { (try? decodeSampleViewAction($0)) != nil }.count

        // then
        #expect(decodedCount == 0)
    }

    @Test func 같은키가두번든항목배열일때_디코딩하면_중복키오류인지() throws {
        // given
        var fixture = try #require(try WireFixture.object("values/SampleViewState.json"))
        let entry = JSONValue.object(["key": .string("1"), "value": .object(["name": .string("a"), "color": .number("1")])])
        fixture["byId"] = .array([entry, entry])

        // when / then
        #expect(throws: BridgeJSONError.duplicateKey("1")) {
            try decodeSampleViewState(.object(fixture))
        }
    }

    @Test func 날짜와UUID를담은액션JSON이있을때_디코딩하면_같은값으로되돌리는지() throws {
        // given
        let json = #"{"kind":"pick","id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","at":1700000000123}"#

        // when
        let action = try decodeSampleViewActionJSON(json)

        // then
        #expect(action == .pick(id: id, at: Date(timeIntervalSince1970: 1_700_000_000.123)))
    }

    @Test(arguments: [
        (#"{"kind":"setPriority","value":6}"#, SampleViewAction.setPriority(.high)),
        (#"{"kind":"setChannel","value":"push_notification"}"#, .setChannel(.push)),
        (#"{"kind":"update","tags":[{"name":"a","color":1}],"counts":{"x":2}}"#, .update(tags: [Tag(name: "a", color: 1)], counts: ["x": 2])),
        (#"{"kind":"update","tags":[],"counts":null}"#, .update(tags: [], counts: nil)),
        (#"{"kind":"upload","value":"AAEC+g=="}"#, .upload(Data([0, 1, 2, 250]))),
        (#"{"kind":"open","value":"https://example.com/a"}"#, .open(URL(string: "https://example.com/a")!)),
        (#"{"kind":"mark","arg0":{"kind":"count","value":2},"labels":["a","b"]}"#, .mark(.count(2), labels: ["a", "b"])),
        (#"{"kind":"resize","width":640,"height":-1,"scale":1.5}"#, .resize(width: 640, height: -1, scale: 1.5)),
        (#"{"kind":"refresh"}"#, .refresh),
    ])
    func 지원타입을담은액션JSON일때_디코딩하면_같은값인지(json: String, expected: SampleViewAction) throws {
        // when / then
        #expect(try decodeSampleViewActionJSON(json) == expected)
    }

    @Test(arguments: [
        #"{"kind":"resize","width":70000,"height":1,"scale":1}"#,
        #"{"kind":"resize","width":1,"height":200,"scale":1}"#,
        #"{"kind":"resize","width":-1,"height":1,"scale":1}"#,
        #"{"kind":"pick","id":"not-a-uuid","at":0}"#,
        #"{"kind":"upload","value":"%%%"}"#,
        #"{"kind":"setPriority","value":3}"#,
        #"{"kind":"setChannel","value":"push"}"#,
        #"{"kind":"open","value":5}"#,
    ])
    func 범위를벗어나거나형식이틀린값일때_디코딩하면_오류를내는지(json: String) {
        // when / then
        #expect(throws: (any Error).self) {
            try decodeSampleViewActionJSON(json)
        }
    }
}

/// 레포 루트의 `Fixtures/wire`를 읽는다.
enum WireFixture {
    private static let root = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .deletingLastPathComponent()
        .appendingPathComponent("Fixtures/wire")

    static func value(_ path: String) throws -> JSONValue {
        let text = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
        return try JSONValue.parse(text)
    }

    static func object(_ path: String) throws -> [String: JSONValue]? {
        guard case .object(let map) = try value(path) else { return nil }
        return map
    }
}
