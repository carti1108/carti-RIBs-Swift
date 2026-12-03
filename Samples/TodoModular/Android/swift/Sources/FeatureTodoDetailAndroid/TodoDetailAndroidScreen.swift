import FeatureTodoDetailInterface
import RIBs
import RIBsChannel
import TodoAndroidSupport

/// 할 일 상세 피처의 Android 화면을 만든다. 뒤로 버튼은 닫기를 요청만 하고, 닫는 일은 부모 RIB이 한다.
@MainActor
public final class TodoDetailAndroidViewFactory: TodoDetailViewFactory {
    public typealias ChannelScreenMaker = @MainActor () -> ChannelScreen<TodoDetailViewState, TodoDetailViewAction>

    private let makeChannelScreen: ChannelScreenMaker

    public init(makeChannelScreen: @escaping ChannelScreenMaker) {
        self.makeChannelScreen = makeChannelScreen
    }

    public func makeTodoDetailView() -> any TodoDetailViewContract {
        TodoDetailAndroidScreen(channelScreen: makeChannelScreen())
    }
}

@MainActor
public final class TodoDetailAndroidScreen: ChannelBridgedScreen<TodoDetailViewState, TodoDetailViewAction>, TodoDetailViewContract {
    public weak var listener: (any TodoDetailPresentableListener)? {
        didSet { setActive(listener != nil) }
    }

    override public func send(_ action: TodoDetailViewAction) { listener?.handle(action) }
}
