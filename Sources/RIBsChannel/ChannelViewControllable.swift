import RIBs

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
    /// 채널 화면으로 바꾼다. 채널 셸의 피처 화면은 모두 `ChannelPlacedScreen`이라 아니면 조립 실수다.
    public var channelPlaced: any ChannelPlacedScreen {
        guard let screen = self as? any ChannelPlacedScreen else {
            preconditionFailure("\(type(of: self)) should conform to \((any ChannelPlacedScreen).self)")
        }
        return screen
    }
}

/// 앱 채널로 그리는 피처 화면의 기반(ADR-0047). ``StateViewContract``를 따르는 피처는 ``StateChannelViewControllable``·``SlotChannelViewControllable``을 그대로 쓰고(ADR-0048),
/// 명령형 계약을 쓰는 앱은 이 클래스를 상속해 계약을 구현한다.
///
/// 셸(Compose, JS)은 생성 스토어의 화면 트리로 그린다. Swift는 상태를 보내고 자리만 정한다(ADR-0041).
/// 피처 화면은 인터랙터가 `listener`를 붙일 때(didBecomeActive) `setActive(true)`, 뗄 때(willResignActive) `setActive(false)`를 부른다.
@MainActor
open class ChannelViewControllable<State, Action>: ChannelPlacedScreen {
    public let channelScreen: ChannelScreen<State, Action>

    public init(channelScreen: ChannelScreen<State, Action>) {
        self.channelScreen = channelScreen
        channelScreen.onAction = { [weak self] action in
            self?.handle(action)
        }
    }

    /// 셸에서 온 액션. 피처 화면이 오버라이드해 listener로 넘긴다.
    open func handle(_ action: Action) {}

    public var channelScreenId: String { channelScreen.id }

    public final func setActive(_ isActive: Bool) { channelScreen.setActive(isActive) }
    public final func placeAtRoot() { channelScreen.placeAtRoot() }
    public final func place(in parentId: String, slot: String) { channelScreen.place(in: parentId, slot: slot) }
    public final func removeFromParent() { channelScreen.removeFromParent() }

    public final func render(_ state: State) {
        channelScreen.render(state)
    }
}

/// ``StateViewContract``를 따르는 어떤 피처든 채널 화면으로 구현한다(ADR-0048). 피처별 클래스가 필요 없다.
/// `onAction`이 설정된 동안(Interactor 활성 구간) 화면이 활성이고, 셸에서 온 액션은 그대로 `onAction`으로 넘긴다.
@MainActor
open class StateChannelViewControllable<State, Action>: ChannelViewControllable<State, Action>, StateViewContract {
    public final var onAction: (@MainActor (Action) -> Void)? {
        didSet { setActive(onAction != nil) }
    }

    override public final func handle(_ action: Action) {
        onAction?(action)
    }
}

/// 자식 슬롯이 있는 계약(``SlotViewContract``)의 채널 화면. 슬롯 case의 `rawValue`가 wire `mount.slot`이다.
@MainActor
open class SlotChannelViewControllable<State, Action, Slot: RawRepresentable>:
    StateChannelViewControllable<State, Action>, SlotViewContract where Slot.RawValue == String
{
    public final func show(_ child: any ViewControllable, in slot: Slot) {
        child.channelPlaced.place(in: channelScreenId, slot: slot.rawValue)
    }

    public final func hide(_ child: any ViewControllable) {
        child.channelPlaced.removeFromParent()
    }
}
