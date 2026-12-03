import RIBs
import RIBsChannel

/// 앱 채널(ADR-0037)에 놓이는 화면. 부모 화면은 공유 코드가 넘긴 `any ViewControllable`을 이 타입으로 바꿔 자리를 정한다(ADR-0041).
@MainActor
public protocol ChannelPlacedScreen: ViewControllable {
    /// 채널 화면 id. 자식을 자기 슬롯에 둘 때 부모 id로 쓴다.
    var channelScreenId: String { get }
    func placeAtRoot()
    func place(in parentId: String, slot: String)
    func removeFromParent()
}

extension ViewControllable {
    /// 채널 화면으로 바꾼다. Android 피처 화면은 모두 `ChannelBridgedScreen`이라 아니면 조립 실수다.
    public var channelPlaced: any ChannelPlacedScreen {
        guard let screen = self as? any ChannelPlacedScreen else {
            preconditionFailure("\(type(of: self)) should conform to \((any ChannelPlacedScreen).self)")
        }
        return screen
    }
}

/// 앱 채널로 그리는 Android 화면의 기반. 피처별 Android 화면이 상속한다.
///
/// Compose는 생성 스토어(`ChannelStore`)의 화면 트리로 그린다. Swift는 자리만 정한다(ADR-0041).
/// 피처 화면은 인터랙터가 `listener`를 붙일 때(didBecomeActive) `setActive(true)`, 뗄 때(willResignActive) `setActive(false)`를 부른다.
@MainActor
open class ChannelBridgedScreen<State, Action>: ChannelPlacedScreen {
    public let channelScreen: ChannelScreen<State, Action>

    public init(channelScreen: ChannelScreen<State, Action>) {
        self.channelScreen = channelScreen
        channelScreen.onAction = { [weak self] action in
            self?.send(action)
        }
    }

    /// 사용자 입력. 피처 화면이 listener로 넘긴다.
    open func send(_ action: Action) {}

    public var channelScreenId: String { channelScreen.id }

    public final func setActive(_ isActive: Bool) { channelScreen.setActive(isActive) }
    public final func placeAtRoot() { channelScreen.placeAtRoot() }
    public final func place(in parentId: String, slot: String) { channelScreen.place(in: parentId, slot: slot) }
    public final func removeFromParent() { channelScreen.removeFromParent() }

    public final func render(_ state: State) {
        channelScreen.render(state)
    }
}
