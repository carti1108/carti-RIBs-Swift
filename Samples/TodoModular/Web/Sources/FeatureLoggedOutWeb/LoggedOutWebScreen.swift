import FeatureLoggedOutInterface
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

@MainActor
public final class LoggedOutWebScreen: ChannelWebScreen<LoggedOutViewState, LoggedOutViewAction>, LoggedOutViewContract {
    public weak var listener: (any LoggedOutPresentableListener)? {
        didSet { setActive(listener != nil) }
    }

    init(channelScreen: ChannelScreen<LoggedOutViewState, LoggedOutViewAction>) {
        super.init(tag: "section", id: "loggedOut", channelScreen: channelScreen)
    }

    override public func handle(_ action: LoggedOutViewAction) { listener?.handle(action) }
}
