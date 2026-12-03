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

/// 피처 하나의 채널 코덱. bridge-gen이 피처마다 이 프로토콜을 따르는 타입(`<Feature>ChannelFeature`)을 만든다.
public protocol ChannelFeature {
    associatedtype State
    associatedtype Action
    /// `mount` 메시지의 `feature`. Swift 피처 이름이다.
    static var name: String { get }
    static func encodeState(_ state: State) -> JSONValue
    static func decodeAction(_ json: JSONValue) throws -> Action
}

/// 화면이 놓인 자리. 부모가 없으면 맨 위 화면이다.
struct ChannelPlacement: Equatable {
    let parentId: String?
    let slot: String?
}

/// 채널이 화면 트리를 다룰 때 보는 화면의 면. `ChannelScreen`이 따른다.
@MainActor
protocol ChannelNode: AnyObject {
    var id: String { get }
    var feature: String { get }
    /// 활성이고 배치됐을 때의 자리. 둘 중 하나라도 아니면 nil.
    var requestedPlacement: ChannelPlacement? { get }
    /// 마지막으로 render한 상태. 올라갈 때 다시 보낸다.
    var lastState: JSONValue? { get }
    func makeDelivery(for action: JSONValue) throws -> Channel.Delivery
}

/// 앱당 하나인 채널. 화면 id를 발급하고, 화면 id 트리를 관리하며, 들어온 메시지를 화면에 나눠 준다.
///
/// 호스트는 받은 문자열을 메인 스레드에서 `receive(_:)`로 넘긴다. `action`은 화면에 보내고,
/// `response`는 기다리던 셸 기능 호출(`call(port:method:args:)`)에 돌려준다(ADR-0043).
///
/// 화면 트리(#46): 화면은 활성(`setActive(true)`)이고 배치됐을(`placeAtRoot()`, `place(in:slot:)`) 때 `mount`한다.
/// 부모 아래 배치한 화면은 부모가 올라가 있을 때만 올라가고, 부모가 내려가면 자식부터 깊은 순서로 내린다.
/// 내려간 부모가 다시 올라가면 그 아래 배치된 활성 자식도 만든 순서대로 다시 올린다.
///
/// 재진입: 호스트로 보내는 중이거나 액션을 전달하는 중에 들어온 액션은 형식만 바로 검사하고,
/// 전달은 큐에 넣었다가 바깥 작업이 끝난 뒤 들어온 순서대로 한다. 그사이 화면이 내려가면 버린다.
///
/// render 합치기(#54): 액션 하나를 전달하는 동안 생긴 `render`는 화면마다 마지막 상태만 남겼다가
/// 그 액션 처리가 끝나는 지점에서 처음 render한 화면 순서대로 보낸다. `mount`·`unmount`는 바로 보내고,
/// 내려간 화면의 대기 render는 버린다. 액션 밖(비동기 작업 등)의 render는 끝나는 지점을 알 수 없어 바로 보낸다.
@MainActor
public final class Channel {
    /// 디코딩한 액션을 화면에 넘기는 일. 전달할 때 화면이 아직 올라가 있는지 다시 본다.
    typealias Delivery = () -> Void

    let host: any ChannelHost
    private var nextScreenNumber = 1
    /// 만든 순서대로 둔 화면. 자식을 다시 올리는 순서가 된다.
    private var nodes: [WeakNode] = []
    /// 올라간 화면과 올라갈 때의 자리.
    private var mounted: [String: ChannelPlacement] = [:]
    private var busyDepth = 0
    private var pendingDeliveries: [Delivery] = []
    private var isDelivering = false
    private var pendingRenders: [(screenId: String, state: JSONValue)] = []
    /// 응답을 기다리는 셸 기능 호출. 키는 요청 id다.
    var pendingCalls: [String: CheckedContinuation<ShellCallResult, Never>] = [:]
    var nextRequestNumber = 1

    public init(host: any ChannelHost) {
        self.host = host
    }

    /// 화면을 만든다. 아직 `mount`를 보내지 않는다. 활성이 되고 배치되면 올라간다.
    public func makeScreen<State, Action>(
        feature: String,
        encodeState: @escaping (State) -> JSONValue,
        decodeAction: @escaping (JSONValue) throws -> Action
    ) -> ChannelScreen<State, Action> {
        let id = String(nextScreenNumber)
        nextScreenNumber += 1
        let screen = ChannelScreen(id: id, feature: feature, channel: self, encodeState: encodeState, decodeAction: decodeAction)
        nodes = nodes.filter { $0.node != nil } + [WeakNode(node: screen)]
        return screen
    }

    /// bridge-gen이 만든 피처 코덱으로 화면을 만든다.
    public func makeScreen<Feature: ChannelFeature>(_ feature: Feature.Type) -> ChannelScreen<Feature.State, Feature.Action> {
        makeScreen(feature: Feature.name, encodeState: Feature.encodeState, decodeAction: Feature.decodeAction)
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
            guard mounted[screenId] != nil, let node = node(id: screenId) else { return }
            let delivery: Delivery
            do {
                delivery = try node.makeDelivery(for: action)
            } catch {
                throw .invalidAction(screenId: screenId)
            }
            pendingDeliveries.append(delivery)
            drainIfIdle()
        case let .response(requestId, result):
            completeCall(requestId: requestId, result: ShellCallResult(wire: result))
        case .mount, .render, .unmount, .request:
            throw .unexpectedOp(message.op)
        }
    }

    func isMounted(_ screenId: String) -> Bool {
        mounted[screenId] != nil
    }

    /// 화면의 활성·배치가 바뀌었을 때 부른다. 올라가야 하면 올리고, 내려가야 하면 자식부터 내린다.
    func update(_ node: any ChannelNode) {
        let target = node.requestedPlacement.flatMap { placement -> ChannelPlacement? in
            guard let parentId = placement.parentId else { return placement }
            return mounted[parentId] == nil ? nil : placement
        }
        if let current = mounted[node.id] {
            if current == target { return }
            unmountSubtree(node.id)
        }
        guard let target else { return }
        mount(node, at: target)
    }

    private func mount(_ node: any ChannelNode, at placement: ChannelPlacement) {
        mounted[node.id] = placement
        send(.mount(screenId: node.id, feature: node.feature, parentId: placement.parentId, slot: placement.slot))
        if let state = node.lastState {
            render(screenId: node.id, state: state)
        }
        let waitingChildren = nodes.compactMap(\.node).filter {
            $0.requestedPlacement?.parentId == node.id && mounted[$0.id] == nil
        }
        for child in waitingChildren {
            update(child)
        }
    }

    private func unmountSubtree(_ screenId: String) {
        let mountedChildren = nodes.compactMap(\.node).map(\.id).filter { mounted[$0]?.parentId == screenId }
        for child in mountedChildren {
            unmountSubtree(child)
        }
        mounted[screenId] = nil
        pendingRenders.removeAll { $0.screenId == screenId }
        send(.unmount(screenId: screenId))
    }

    private func node(id: String) -> (any ChannelNode)? {
        nodes.lazy.compactMap(\.node).first { $0.id == id }
    }

    func send(_ message: ChannelMessage) {
        busyDepth += 1
        host.send(message.encoded())
        busyDepth -= 1
        drainIfIdle()
    }

    /// 액션 전달 중이면 화면의 마지막 상태로 모아 두고, 아니면 바로 보낸다.
    func render(screenId: String, state: JSONValue) {
        guard isDelivering else {
            send(.render(screenId: screenId, state: state))
            return
        }
        if let index = pendingRenders.firstIndex(where: { $0.screenId == screenId }) {
            pendingRenders[index].state = state
        } else {
            pendingRenders.append((screenId, state))
        }
    }

    /// 바깥 작업이 없을 때만 큐를 비운다. 전달 중 들어온 액션은 같은 루프에서 차례로 처리한다.
    /// 액션 하나를 전달한 뒤마다 모아 둔 render를 보낸다. 그 render를 보내는 중 들어온 액션은 다음 차례가 된다.
    private func drainIfIdle() {
        guard busyDepth == 0 else { return }
        busyDepth += 1
        while !pendingDeliveries.isEmpty {
            let delivery = pendingDeliveries.removeFirst()
            isDelivering = true
            delivery()
            isDelivering = false
            flushPendingRenders()
        }
        busyDepth -= 1
    }

    private func flushPendingRenders() {
        let renders = pendingRenders
        pendingRenders = []
        for render in renders {
            send(.render(screenId: render.screenId, state: render.state))
        }
    }
}

private struct WeakNode {
    weak var node: (any ChannelNode)?
}
