import FeatureLoggedInInterface
import RIBs
import RIBsChannel
import TodoAndroidSupport

/// 로그인 피처의 Android 화면을 만든다. 자식 화면은 `LoggedInSlot` 자리에만 두어 자식 피처를 모른다.
@MainActor
public final class LoggedInAndroidViewFactory: LoggedInViewFactory {
    public typealias ChannelScreenMaker = @MainActor () -> ChannelScreen<LoggedInViewState, LoggedInViewAction>

    private let makeChannelScreen: ChannelScreenMaker

    public init(makeChannelScreen: @escaping ChannelScreenMaker) {
        self.makeChannelScreen = makeChannelScreen
    }

    public func makeLoggedInView() -> any LoggedInViewContract {
        LoggedInAndroidScreen(channelScreen: makeChannelScreen())
    }
}

/// 목록은 `list`, 상세는 `detail` 슬롯에 둔다(ADR-0041). 상세가 목록을 가리는 것은 Compose 셸 뷰가 정한다.
/// 시스템 뒤로 가기는 `handleBackPress`로 공유 코드를 거치므로 Kotlin 쪽에 화면을 직접 닫는 경로가 없다.
@MainActor
public final class LoggedInAndroidScreen: ChannelBridgedScreen<LoggedInViewState, LoggedInViewAction>, LoggedInViewContract {
    public weak var listener: (any LoggedInPresentableListener)? {
        didSet { setActive(listener != nil) }
    }
    private var list: (any ChannelPlacedScreen)?
    private var detail: (any ChannelPlacedScreen)?

    public func showList(_ screen: any ViewControllable) {
        list = place(screen, replacing: list, in: .list)
    }

    public func showDetail(_ screen: any ViewControllable) {
        detail = place(screen, replacing: detail, in: .detail)
    }

    public func hideDetail(_ screen: any ViewControllable) {
        guard let detail, detail === screen else { return }
        detail.removeFromParent()
        self.detail = nil
    }

    override public func send(_ action: LoggedInViewAction) { listener?.handle(action) }

    private func place(
        _ screen: any ViewControllable,
        replacing previous: (any ChannelPlacedScreen)?,
        in slot: LoggedInSlot
    ) -> any ChannelPlacedScreen {
        let next = screen.channelPlaced
        if let previous, previous !== next { previous.removeFromParent() }
        next.place(in: channelScreenId, slot: slot.rawValue)
        return next
    }
}
