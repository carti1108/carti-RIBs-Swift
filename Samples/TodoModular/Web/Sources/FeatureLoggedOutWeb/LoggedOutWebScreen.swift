import FeatureLoggedOutInterface
import JavaScriptKit
import RIBs
import RIBsChannel
import TodoWebSupport

/// 로그아웃 피처의 웹 화면을 만든다. 상태와 액션은 앱 채널로 오간다(ADR-0037).
/// 채널 화면의 코덱(bridge-gen 생성물)은 조립 쪽에 있어 `makeChannelScreen`으로 받는다.
@MainActor
public final class LoggedOutWebViewFactory: LoggedOutViewFactory {
    public typealias ChannelScreenMaker = @MainActor () -> ChannelScreen<LoggedOutViewState, LoggedOutViewAction>

    private let makeChannelScreen: ChannelScreenMaker

    public init(makeChannelScreen: @escaping ChannelScreenMaker) {
        self.makeChannelScreen = makeChannelScreen
    }

    public func makeLoggedOutView() -> any LoggedOutViewContract {
        LoggedOutWebScreen(channelScreen: makeChannelScreen())
    }
}

/// 자리(`element`)는 Swift가 만들고 슬롯이 배치한다. JS 호스트는 `mount` 때 `data-screen-id`로 자리를 찾아 그린다.
/// 인터랙터가 `listener`를 붙이면(didBecomeActive) mount하고, 떼면(willResignActive) unmount한다.
@MainActor
public final class LoggedOutWebScreen: DOMScreen, LoggedOutViewContract {
    public let element: JSObject
    private let channelScreen: ChannelScreen<LoggedOutViewState, LoggedOutViewAction>

    public weak var listener: (any LoggedOutPresentableListener)? {
        didSet {
            if listener == nil {
                channelScreen.unmount()
            } else {
                DOMBuilder.prepareChannelHost(element, screenId: channelScreen.id)
                channelScreen.mount()
            }
        }
    }

    init(channelScreen: ChannelScreen<LoggedOutViewState, LoggedOutViewAction>) {
        element = DOMBuilder.element("section", id: "loggedOut")
        self.channelScreen = channelScreen
        channelScreen.onAction = { [weak self] action in
            self?.listener?.handle(action)
        }
    }

    public func render(_ state: LoggedOutViewState) { channelScreen.render(state) }
}
