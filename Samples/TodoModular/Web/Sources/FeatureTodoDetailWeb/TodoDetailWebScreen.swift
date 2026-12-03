import FeatureTodoDetailInterface
import RIBs
import RIBsChannel
import TodoWebSupport

/// 할 일 상세 피처의 웹 화면을 만든다. 채널 화면의 코덱(bridge-gen 생성물)은 조립 쪽이 `makeChannelScreen`으로 준다.
@MainActor
public final class TodoDetailWebViewFactory: TodoDetailViewFactory {
    public typealias ChannelScreenMaker = @MainActor () -> ChannelScreen<TodoDetailViewState, TodoDetailViewAction>

    private let makeChannelScreen: ChannelScreenMaker

    public init(makeChannelScreen: @escaping ChannelScreenMaker) {
        self.makeChannelScreen = makeChannelScreen
    }

    public func makeTodoDetailView() -> any TodoDetailViewContract {
        TodoDetailWebScreen(channelScreen: makeChannelScreen())
    }
}

/// 상태와 액션은 앱 채널로 오간다(ADR-0037).
@MainActor
public final class TodoDetailWebScreen: ChannelWebScreen<TodoDetailViewState, TodoDetailViewAction>, TodoDetailViewContract {
    public weak var listener: (any TodoDetailPresentableListener)? {
        didSet { setActive(listener != nil) }
    }

    init(channelScreen: ChannelScreen<TodoDetailViewState, TodoDetailViewAction>) {
        super.init(tag: "section", id: "todoDetail", channelScreen: channelScreen)
    }

    override public func handle(_ action: TodoDetailViewAction) { listener?.handle(action) }
}
