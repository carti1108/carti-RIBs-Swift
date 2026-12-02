import FeatureTodoListInterface
import RIBs
import RIBsChannel
import TodoAndroidSupport

/// 할 일 목록 피처의 Android 화면을 만든다.
@MainActor
public final class TodoListAndroidViewFactory: TodoListViewFactory {
    public typealias ChannelScreenMaker = @MainActor () -> ChannelScreen<TodoListViewState, TodoListViewAction>

    nonisolated public static let kind = "todoList"
    private let context: ScreenContext
    private let makeChannelScreen: ChannelScreenMaker

    public init(context: ScreenContext, makeChannelScreen: @escaping ChannelScreenMaker) {
        self.context = context
        self.makeChannelScreen = makeChannelScreen
    }

    public func makeTodoListView() -> any TodoListViewContract {
        TodoListAndroidScreen(context: context, channelScreen: makeChannelScreen())
    }
}

@MainActor
public final class TodoListAndroidScreen: ChannelBridgedScreen<TodoListViewState, TodoListViewAction>, TodoListViewContract {
    public weak var listener: (any TodoListPresentableListener)? {
        didSet { setActive(listener != nil) }
    }

    init(context: ScreenContext, channelScreen: ChannelScreen<TodoListViewState, TodoListViewAction>) {
        super.init(kind: TodoListAndroidViewFactory.kind, context: context, initialState: TodoListViewState(), channelScreen: channelScreen)
    }

    override public func send(_ action: TodoListViewAction) { listener?.handle(action) }
}
