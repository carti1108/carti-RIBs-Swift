/// 채널 메시지 안의 JSON 값. Foundation 없이 쓰려고 직접 둔다(ADR-0004, ADR-0037).
///
/// 숫자는 받은 텍스트 그대로 `number`에 담는다. `Int64`·`Decimal`처럼 `Double`로 바꾸면
/// 잃는 값을 해석하는 쪽이 정하게 하려는 것이다. 직접 만들 때는 JSON 숫자 문법에 맞는 텍스트를 넣는다.
public enum JSONValue: Equatable, Sendable {
    case null
    case bool(Bool)
    case number(String)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    /// 공백 없는 JSON 텍스트. 객체 키는 정렬해 써서 같은 값이면 같은 텍스트가 나온다.
    public var serialized: String {
        var writer = JSONWriter()
        writer.write(self)
        return writer.result
    }

    /// JSON 텍스트 하나를 읽는다. 문서 전체가 값 하나여야 한다.
    public static func parse(_ text: String) throws(JSONError) -> JSONValue {
        try JSONParser.parse(text)
    }
}

public enum JSONError: Error, Equatable, Sendable {
    case invalidJSON
}

struct JSONWriter {
    private(set) var result = ""

    mutating func write(_ value: JSONValue) {
        switch value {
        case .null: result.append("null")
        case .bool(let flag): result.append(flag ? "true" : "false")
        case .number(let raw): result.append(raw)
        case .string(let text): writeString(text)
        case .array(let items):
            result.append("[")
            for (index, item) in items.enumerated() {
                if index > 0 { result.append(",") }
                write(item)
            }
            result.append("]")
        case .object(let map):
            writeObject(map.keys.sorted().map { ($0, map[$0]!) })
        }
    }

    /// 키 순서를 호출한 쪽이 정한다. envelope처럼 `v`·`op`를 앞에 두고 싶을 때 쓴다.
    mutating func writeObject(_ fields: [(String, JSONValue)]) {
        result.append("{")
        for (index, (key, value)) in fields.enumerated() {
            if index > 0 { result.append(",") }
            writeString(key)
            result.append(":")
            write(value)
        }
        result.append("}")
    }

    private mutating func writeString(_ text: String) {
        result.append("\"")
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x22: result.append("\\\"")
            case 0x5C: result.append("\\\\")
            case 0x08: result.append("\\b")
            case 0x0C: result.append("\\f")
            case 0x0A: result.append("\\n")
            case 0x0D: result.append("\\r")
            case 0x09: result.append("\\t")
            case 0x00..<0x20:
                let hex = String(scalar.value, radix: 16)
                result.append("\\u" + String(repeating: "0", count: 4 - hex.count) + hex)
            default:
                result.unicodeScalars.append(scalar)
            }
        }
        result.append("\"")
    }
}
