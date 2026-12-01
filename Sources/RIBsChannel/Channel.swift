/// 코어 → 호스트 방향의 문자열 전송. 앱이 FFI(BridgeJS `@JS`, swift-java export)로 구현한다(ADR-0037).
@MainActor
public protocol ChannelHost: AnyObject {
    func send(_ message: String)
}

public enum ChannelError: Error, Equatable, Sendable {
    /// 메시지 형식이 wire-format.md와 맞지 않는다.
    case malformed(ChannelMessageError)
    /// 호스트가 코어 → 호스트 방향의 `op`를 보냈다.
    case unexpectedOp(String)
    /// 화면의 액션 디코더가 `action` 값을 읽지 못했다.
    case invalidAction(screenId: String)
}

/// 앱당 하나인 채널. 화면 id를 발급하고 들어온 메시지를 화면에 나눠 준다.
///
/// 호스트는 받은 문자열을 메인 스레드에서 `receive(_:)`로 넘긴다. 지금은 `action`만 화면에 보내고,
/// `response`는 포트 프록시(#45)가 생기기 전까지 받을 곳이 없어 버린다.
@MainActor
public final class Channel {
    private let host: any ChannelHost
    private var nextScreenNumber = 1
    private var actionHandlers: [String: (JSONValue) throws -> Void] = [:]

    public init(host: any ChannelHost) {
        self.host = host
    }

    /// 화면을 만든다. 아직 `mount`를 보내지 않는다. 화면이 보일 때 `ChannelScreen.mount()`를 부른다.
    public func makeScreen<State, Action>(
        feature: String,
        encodeState: @escaping (State) -> JSONValue,
        decodeAction: @escaping (JSONValue) throws -> Action
    ) -> ChannelScreen<State, Action> {
        let id = String(nextScreenNumber)
        nextScreenNumber += 1
        return ChannelScreen(id: id, feature: feature, channel: self, encodeState: encodeState, decodeAction: decodeAction)
    }

    /// 호스트가 보낸 메시지 하나를 처리한다. 내려간 화면의 `action`은 버린다.
    public func receive(_ text: String) throws(ChannelError) {
        let message: ChannelMessage
        do {
            message = try ChannelMessage.decode(text)
        } catch {
            throw .malformed(error)
        }
        switch message {
        case let .action(screenId, action):
            guard let handler = actionHandlers[screenId] else { return }
            do {
                try handler(action)
            } catch {
                throw .invalidAction(screenId: screenId)
            }
        case .response:
            return
        case .mount, .render, .unmount, .request:
            throw .unexpectedOp(message.op)
        }
    }

    func send(_ message: ChannelMessage) {
        host.send(message.encoded())
    }

    func add(screenId: String, handler: @escaping (JSONValue) throws -> Void) {
        actionHandlers[screenId] = handler
    }

    func remove(screenId: String) {
        actionHandlers[screenId] = nil
    }
}

/// 채널 위의 화면 하나. 플랫폼 뷰 계약(`render(state)`, listener로 `ViewAction`)을 채널 메시지로 바꾼다.
///
/// `mount()`부터 `unmount()`까지만 메시지를 주고받는다. 플랫폼 화면은 인터랙터가 활성일 때 mount하고
/// `willResignActive`에서 unmount한다. 다시 mount하면 같은 id로 다시 보낸다.
@MainActor
public final class ChannelScreen<State, Action> {
    public let id: String
    public let feature: String
    /// 호스트에서 온 액션. 보통 뷰 계약의 listener로 넘긴다.
    public var onAction: ((Action) -> Void)?
    public private(set) var isMounted = false

    // 채널은 핸들러에서 화면을 weak로 잡으므로 순환 참조가 없다.
    private let channel: Channel
    private let encodeState: (State) -> JSONValue
    private let decodeAction: (JSONValue) throws -> Action

    init(
        id: String,
        feature: String,
        channel: Channel,
        encodeState: @escaping (State) -> JSONValue,
        decodeAction: @escaping (JSONValue) throws -> Action
    ) {
        self.id = id
        self.feature = feature
        self.channel = channel
        self.encodeState = encodeState
        self.decodeAction = decodeAction
    }

    /// `mount`를 보내고 액션을 받기 시작한다. 이미 올라가 있으면 아무것도 하지 않는다.
    public func mount() {
        guard !isMounted else { return }
        isMounted = true
        channel.add(screenId: id) { [weak self] json in
            try self?.deliver(json)
        }
        channel.send(.mount(screenId: id, feature: feature, parentId: nil, slot: nil))
    }

    /// 상태 전체를 `render`로 보낸다. 올라가 있지 않으면 아무것도 하지 않는다.
    public func render(_ state: State) {
        guard isMounted else { return }
        channel.send(.render(screenId: id, state: encodeState(state)))
    }

    /// `unmount`를 보내고 액션을 받지 않는다. 올라가 있지 않으면 아무것도 하지 않는다.
    public func unmount() {
        guard isMounted else { return }
        isMounted = false
        channel.remove(screenId: id)
        channel.send(.unmount(screenId: id))
    }

    private func deliver(_ json: JSONValue) throws {
        let action = try decodeAction(json)
        onAction?(action)
    }
}
