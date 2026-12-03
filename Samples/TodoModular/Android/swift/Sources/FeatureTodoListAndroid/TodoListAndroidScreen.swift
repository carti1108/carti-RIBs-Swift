import FeatureTodoListInterface
import RIBs
import RIBsChannel
import TodoAndroidSupport

/// 할 일 목록 피처의 Android 화면을 만든다.
@MainActor
public final class TodoListAndroidViewFactory: TodoListViewFactory {
    public typealias ChannelScreenMaker = @MainActor () -> ChannelScreen<TodoListViewState, TodoListViewAction>

    private let makeChannelScreen: ChannelScreenMaker

    public init(makeChannelScreen: @escaping ChannelScreenMaker) {
        self.makeChannelScreen = makeChannelScreen
    }

    public func makeTodoListView() -> any TodoListViewContract {
        TodoListAndroidScreen(channelScreen: makeChannelScreen())
    }
}

@MainActor
public final class TodoListAndroidScreen: ChannelBridgedScreen<TodoListViewState, TodoListViewAction>, TodoListViewContract {
    public weak var listener: (any TodoListPresentableListener)? {
        didSet { setActive(listener != nil) }
    }

    override public func send(_ action: TodoListViewAction) { listener?.handle(action) }
}
