import RIBs
import RIBsAndroid
import RIBsChannel

/// 앱 채널(ADR-0037)로 그리는 Android 화면의 기반. 피처별 Android 화면이 상속한다.
///
/// 배치는 #46 전까지 화면 트리가 정한다. 트리 노드에 `channelScreenId`를 넣고, Kotlin은 그 id로 채널 상태를 찾는다.
/// 피처 화면은 인터랙터가 `listener`를 붙일 때(didBecomeActive) `setActive(true)`, 뗄 때(willResignActive) `setActive(false)`를 부른다.
/// 테스트는 `send(_:)`로 Kotlin 입력을 흉내 낸다.
@MainActor
open class ChannelBridgedScreen<State, Action>: BridgedScreen<State> {
    /// Kotlin `channelScreenId(node)`와 같은 키.
    public static var channelScreenIdKey: String { "channelScreenId" }

    public let channelScreen: ChannelScreen<State, Action>

    public init(kind: String, context: ScreenContext, initialState: State, channelScreen: ChannelScreen<State, Action>) {
        self.channelScreen = channelScreen
        super.init(kind: kind, context: context, initialState: initialState)
        channelScreen.onAction = { [weak self] action in
            self?.send(action)
        }
    }

    /// 사용자 입력. 피처 화면이 listener로 넘긴다.
    open func send(_ action: Action) {}

    public final func setActive(_ isActive: Bool) {
        if isActive {
            channelScreen.mount()
        } else {
            channelScreen.unmount()
        }
    }

    public final func render(_ state: State) {
        setViewState(state)
        channelScreen.render(state)
    }

    override open func state() -> [String: RibValue] {
        [Self.channelScreenIdKey: .string(channelScreen.id)]
    }
}
