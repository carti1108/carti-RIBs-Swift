import FeatureTodoListInterface
import RIBs
import RIBsChannel
import TodoWebSupport

/// 할 일 목록 피처의 웹 화면을 만든다. 채널 화면의 코덱(bridge-gen 생성물)은 조립 쪽이 `makeChannelScreen`으로 준다.
@MainActor
public final class TodoListWebViewFactory: TodoListViewFactory {
    public typealias ChannelScreenMaker = @MainActor () -> ChannelScreen<TodoListViewState, TodoListViewAction>

    private let makeChannelScreen: ChannelScreenMaker

    public init(makeChannelScreen: @escaping ChannelScreenMaker) {
        self.makeChannelScreen = makeChannelScreen
    }

    public func makeTodoListView() -> any TodoListViewContract {
        TodoListWebScreen(channelScreen: makeChannelScreen())
    }
}

/// 상태와 액션은 앱 채널로 오간다(ADR-0037).
@MainActor
public final class TodoListWebScreen: ChannelWebScreen<TodoListViewState, TodoListViewAction>, TodoListViewContract {
    public weak var listener: (any TodoListPresentableListener)? {
        didSet { setActive(listener != nil) }
    }

    init(channelScreen: ChannelScreen<TodoListViewState, TodoListViewAction>) {
        super.init(tag: "ul", id: "todoList", channelScreen: channelScreen)
    }

    override public func handle(_ action: TodoListViewAction) { listener?.handle(action) }
}
