#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif
import BridgeGenSampleInterface
import Testing

/// 생성된 Swift 코덱(`Generated/BridgeCodec.swift`)을 실제로 컴파일해 wire 형태를 확인한다(#42).
struct RoundTripTests {
    private let id = UUID(uuidString: "6F9619FF-8B86-D011-B42D-00C04FC964FF")!

    private func state(
        tiny: Int8 = -8,
        createdAt: Date = Date(timeIntervalSince1970: 1_700_000_000.123),
        badge: Badge = .label(text: "새 글", until: nil)
    ) -> SampleViewState {
        SampleViewState(
            tiny: tiny, small: -300, medium: 70_000, big: 9_000_000_000, plain: 42,
            ubyte: 255, ushort: 65_535, uint: 4_000_000_000, ratio: 0.5, score: 1.25,
            flag: true, title: "줄\n바꿈 \"따옴표\"", createdAt: createdAt,
            link: URL(string: "https://example.com/a?b=1")!, id: id, blob: Data([0, 1, 2, 250]),
            tags: [Tag(name: "swift", color: 3)], labels: ["b", "c", "a"], counts: ["b": 2, "a": 1],
            nested: ["x": [Tag(name: "t", color: 0), nil]], optionalLink: nil,
            priority: .normal, channel: .push, mood: .busy, badge: badge, history: [.none, .count(3)]
        )
    }

    @Test func 모든지원타입을담은상태가있을때_JSON으로인코딩하면_약속한wire형태로쓰는지() {
        // given
        let value = state()
        let expected = #"{"tiny":-8,"small":-300,"medium":70000,"big":9000000000,"plain":42,"ubyte":255,"ushort":65535,"uint":4000000000,"ratio":0.5,"score":1.25,"flag":true,"title":"줄\n바꿈 \"따옴표\"","createdAt":1700000000123,"link":"https://example.com/a?b=1","id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","blob":"AAEC+g==","tags":[{"name":"swift","color":3}],"labels":["a","b","c"],"counts":{"a":1,"b":2},"nested":{"x":[{"name":"t","color":0},null]},"optionalLink":null,"priority":5,"channel":"push_notification","mood":"busy","badge":{"kind":"label","text":"새 글","until":null},"history":[{"kind":"none"},{"kind":"count","value":3}]}"#

        // when
        let json = encodeSampleViewStateJSON(value)

        // then
        #expect(json == expected)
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
    ])
    func 범위를벗어나거나형식이틀린값일때_디코딩하면_오류를내는지(json: String) {
        // when / then
        #expect(throws: (any Error).self) {
            try decodeSampleViewActionJSON(json)
        }
    }
}
