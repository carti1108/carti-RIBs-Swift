/// 채널 위의 화면 하나. 플랫폼 뷰 계약(`render(state)`, listener로 `ViewAction`)을 채널 메시지로 바꾼다.
///
/// 두 가지가 모두 맞을 때 `mount`를 보낸다.
/// - 활성: 플랫폼 화면이 인터랙터가 활성일 때 `setActive(true)`, `willResignActive`에서 `setActive(false)`를 부른다.
/// - 배치: 루트 화면이 `placeAtRoot()`, 부모 화면이 자식을 보여 줄 때 `place(in:slot:)`, 뗄 때 `removeFromParent()`를 부른다.
///
/// 다시 올라가면 같은 id로 `mount`하고 마지막 상태를 다시 보낸다.
@MainActor
public final class ChannelScreen<State, Action>: ChannelNode {
    public let id: String
    public let feature: String
    /// 호스트에서 온 액션. 보통 뷰 계약의 listener로 넘긴다.
    public var onAction: ((Action) -> Void)?
    public private(set) var isActive = false
    /// 호스트가 이 화면을 알고 있는지. `mount`를 보낸 뒤부터 `unmount`를 보내기 전까지 true다.
    public var isMounted: Bool { channel.isMounted(id) }

    // 채널은 화면을 weak로 잡으므로 순환 참조가 없다.
    private let channel: Channel
    private let encodeState: (State) -> JSONValue
    private let decodeAction: (JSONValue) throws -> Action
    private var placement: ChannelPlacement?
    private(set) var lastState: JSONValue?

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

    var requestedPlacement: ChannelPlacement? { isActive ? placement : nil }

    /// 인터랙터 활성 여부. 배치된 화면이면 `mount`·`unmount`가 따라 나간다.
    public func setActive(_ isActive: Bool) {
        guard self.isActive != isActive else { return }
        self.isActive = isActive
        channel.update(self)
    }

    /// 부모 없는 맨 위 화면으로 둔다. 앱 루트가 자식 RIB 화면을 보여 줄 때 쓴다.
    public func placeAtRoot() {
        setPlacement(ChannelPlacement(parentId: nil, slot: nil))
    }

    /// 부모 화면(`parentId`)의 `slot`에 둔다. 슬롯 이름은 부모 피처의 Interface가 선언한 `<Feature>Slot`의 case다.
    /// 다른 자리로 옮기면 `unmount` 뒤 새 자리로 `mount`한다.
    public func place(in parentId: String, slot: String) {
        precondition(parentId != id, "ChannelScreen \(id) cannot be placed in itself")
        setPlacement(ChannelPlacement(parentId: parentId, slot: slot))
    }

    /// 자리에서 뺀다. 올라가 있었으면 자식과 함께 `unmount`한다.
    public func removeFromParent() {
        setPlacement(nil)
    }

    /// 상태 전체를 `render`로 보낸다. 액션을 처리하는 중이면 그 액션이 끝날 때 마지막 상태만 보낸다.
    /// 올라가 있지 않으면 보내지 않고 기억했다가 올라갈 때 보낸다.
    public func render(_ state: State) {
        let json = encodeState(state)
        lastState = json
        guard isMounted else { return }
        channel.render(screenId: id, state: json)
    }

    func makeDelivery(for action: JSONValue) throws -> Channel.Delivery {
        let decoded = try decodeAction(action)
        return { [weak self] in
            guard let self, isMounted else { return }
            onAction?(decoded)
        }
    }

    private func setPlacement(_ placement: ChannelPlacement?) {
        guard self.placement != placement else { return }
        self.placement = placement
        channel.update(self)
    }
}
