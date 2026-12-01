import FeatureLoggedOutInterface
import RIBs
import RIBsChannel
import TodoAndroidSupport

/// 로그아웃 피처의 Android 화면을 만든다. Kotlin `:feature:loggedout:adapter`가 짝이다.
/// 상태와 액션은 앱 채널로 오간다(ADR-0037). 채널 화면의 코덱(bridge-gen 생성물)은 조립 쪽에 있어 `makeChannelScreen`으로 받는다.
@MainActor
public final class LoggedOutAndroidViewFactory: LoggedOutViewFactory {
    public typealias ChannelScreenMaker = @MainActor () -> ChannelScreen<LoggedOutViewState, LoggedOutViewAction>

    nonisolated public static let kind = "loggedOut"
    private let context: ScreenContext
    private let makeChannelScreen: ChannelScreenMaker

    public init(context: ScreenContext, makeChannelScreen: @escaping ChannelScreenMaker) {
        self.context = context
        self.makeChannelScreen = makeChannelScreen
    }

    public func makeLoggedOutView() -> any LoggedOutViewContract {
        LoggedOutAndroidScreen(context: context, channelScreen: makeChannelScreen())
    }
}

/// 화면 트리 노드에 채널 화면 id(`channelScreenId`)를 넣는다. Kotlin은 그 id로 채널 상태를 찾는다.
/// 배치는 #46 전까지 화면 트리가 정한다. 인터랙터가 `listener`를 붙이면(didBecomeActive) mount하고,
/// 떼면(willResignActive) unmount한다. 이름 입력값은 Kotlin 화면이 들고 있다가 로그인 입력 때 인자로 넘긴다.
@MainActor
public final class LoggedOutAndroidScreen: BridgedScreen<LoggedOutViewState>, LoggedOutViewContract {
    public static let channelScreenIdKey = "channelScreenId"

    private let channelScreen: ChannelScreen<LoggedOutViewState, LoggedOutViewAction>

    public weak var listener: (any LoggedOutPresentableListener)? {
        didSet {
            if listener == nil {
                channelScreen.unmount()
            } else {
                channelScreen.mount()
            }
        }
    }

    init(context: ScreenContext, channelScreen: ChannelScreen<LoggedOutViewState, LoggedOutViewAction>) {
        self.channelScreen = channelScreen
        super.init(kind: LoggedOutAndroidViewFactory.kind, context: context, initialState: LoggedOutViewState())
        channelScreen.onAction = { [weak self] action in
            self?.send(action)
        }
    }

    override public func state() -> [String: RibValue] {
        [Self.channelScreenIdKey: .string(channelScreen.id)]
    }

    public func render(_ state: LoggedOutViewState) {
        setViewState(state)
        channelScreen.render(state)
    }

    public func send(_ action: LoggedOutViewAction) { listener?.handle(action) }
}
