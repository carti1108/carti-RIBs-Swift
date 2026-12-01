import Testing
@testable import RIBsChannel

struct JSONValueTests {
    @Test
    func 중첩된값을_직렬화후파싱하면_같은값인지() throws {
        // given
        let value = JSONValue.object([
            "name": .string("김\"철수\"\n"),
            "age": .number("42"),
            "ratio": .number("-1.5e3"),
            "tags": .array([.bool(true), .bool(false), .null]),
            "nested": .object(["empty": .array([]), "map": .object([:])]),
        ])

        // when
        let parsed = try JSONValue.parse(value.serialized)

        // then
        #expect(parsed == value)
    }

    @Test
    func 객체를_직렬화하면_키를정렬해쓰는지() {
        // given
        let value = JSONValue.object(["b": .number("1"), "a": .number("2")])

        // when
        let text = value.serialized

        // then
        #expect(text == #"{"a":2,"b":1}"#)
    }

    @Test
    func 제어문자가든문자열일때_유니코드이스케이프로쓰는지() {
        // when / then
        #expect(JSONValue.string("\u{01}").serialized == #""\u0001""#)
    }

    @Test
    func 서로게이트쌍이스케이프를_파싱하면_한글자로합치는지() throws {
        // when
        let value = try JSONValue.parse(#""\ud83d\ude00""#)

        // then
        #expect(value == .string("😀"))
    }

    @Test
    func 공백이섞인문서를_파싱하면_공백을무시하는지() throws {
        // when
        let value = try JSONValue.parse(" {\n\t\"a\" : [ 1 , 2 ] } ")

        // then
        #expect(value == .object(["a": .array([.number("1"), .number("2")])]))
    }

    @Test(arguments: ["", "{", "[1,]", "{\"a\" 1}", "tru", "\"abc", "1 2", "{\"a\":1,}", "\"\\x\"", "\"\\ud83d\"", "-"])
    func 잘못된JSON일때_파싱하면_오류를던지는지(text: String) {
        // when / then
        #expect(throws: JSONError.invalidJSON) {
            try JSONValue.parse(text)
        }
    }
}
