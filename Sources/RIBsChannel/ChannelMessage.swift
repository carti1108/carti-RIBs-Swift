/// 채널 envelope. 형식은 `docs/wire-format.md`가 원본이다.
public enum ChannelMessage: Equatable, Sendable {
    // 코어 → 호스트
    case mount(screenId: String, feature: String, parentId: String?, slot: String?)
    case render(screenId: String, state: JSONValue)
    case unmount(screenId: String)
    case request(requestId: String, port: String, method: String, args: JSONValue)
    // 호스트 → 코어
    case action(screenId: String, action: JSONValue)
    case response(requestId: String, result: JSONValue)

    /// 이 구현이 쓰고 읽는 wire 버전.
    public static let version = 1

    public var op: String {
        switch self {
        case .mount: "mount"
        case .render: "render"
        case .unmount: "unmount"
        case .request: "request"
        case .action: "action"
        case .response: "response"
        }
    }

    /// `v`, `op`, 나머지 필드 순으로 쓴다. 값이 없는 선택 필드는 뺀다.
    public func encoded() -> String {
        var writer = JSONWriter()
        writer.writeObject([("v", .number(String(Self.version))), ("op", .string(op))] + fields)
        return writer.result
    }

    private var fields: [(String, JSONValue)] {
        switch self {
        case let .mount(screenId, feature, parentId, slot):
            var fields: [(String, JSONValue)] = [("screenId", .string(screenId)), ("feature", .string(feature))]
            if let parentId { fields.append(("parentId", .string(parentId))) }
            if let slot { fields.append(("slot", .string(slot))) }
            return fields
        case let .render(screenId, state):
            return [("screenId", .string(screenId)), ("state", state)]
        case let .unmount(screenId):
            return [("screenId", .string(screenId))]
        case let .request(requestId, port, method, args):
            return [("requestId", .string(requestId)), ("port", .string(port)), ("method", .string(method)), ("args", args)]
        case let .action(screenId, action):
            return [("screenId", .string(screenId)), ("action", action)]
        case let .response(requestId, result):
            return [("requestId", .string(requestId)), ("result", result)]
        }
    }

    public static func decode(_ text: String) throws(ChannelMessageError) -> ChannelMessage {
        let value: JSONValue
        do {
            value = try JSONValue.parse(text)
        } catch {
            throw .invalidJSON
        }
        guard case .object(let map) = value else { throw .expectedObject }
        let fields = Fields(map: map)
        guard case .number(let version)? = map["v"], version == String(Self.version) else {
            if case .number(let version)? = map["v"] { throw .unsupportedVersion(version) }
            throw .unsupportedVersion(nil)
        }
        let op = try fields.string("op")
        switch op {
        case "mount":
            return .mount(
                screenId: try fields.string("screenId"),
                feature: try fields.string("feature"),
                parentId: try fields.optionalString("parentId"),
                slot: try fields.optionalString("slot")
            )
        case "render":
            return .render(screenId: try fields.string("screenId"), state: try fields.value("state"))
        case "unmount":
            return .unmount(screenId: try fields.string("screenId"))
        case "request":
            return .request(
                requestId: try fields.string("requestId"),
                port: try fields.string("port"),
                method: try fields.string("method"),
                args: try fields.value("args")
            )
        case "action":
            return .action(screenId: try fields.string("screenId"), action: try fields.value("action"))
        case "response":
            return .response(requestId: try fields.string("requestId"), result: try fields.value("result"))
        default:
            throw .unknownOp(op)
        }
    }
}

public enum ChannelMessageError: Error, Equatable, Sendable {
    case invalidJSON
    case expectedObject
    /// `v`가 없거나(nil) 모르는 버전이다. 받은 숫자 텍스트를 담는다.
    case unsupportedVersion(String?)
    case unknownOp(String)
    /// 필드가 없거나 타입이 맞지 않는다.
    case missingField(String)
}

private struct Fields {
    let map: [String: JSONValue]

    func value(_ name: String) throws(ChannelMessageError) -> JSONValue {
        guard let value = map[name] else { throw .missingField(name) }
        return value
    }

    func string(_ name: String) throws(ChannelMessageError) -> String {
        guard case .string(let text)? = map[name] else { throw .missingField(name) }
        return text
    }

    /// 없거나 `null`이면 nil이다(wire-format.md 버전 규칙).
    func optionalString(_ name: String) throws(ChannelMessageError) -> String? {
        switch map[name] {
        case nil, .null?: return nil
        case .string(let text)?: return text
        default: throw .missingField(name)
        }
    }
}
