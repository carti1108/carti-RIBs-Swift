import FeatureLoggedInInterface
import FeatureLoggedOutInterface
import FeatureTodoDetailInterface
import FeatureTodoListInterface
import RIBs
import RIBsChannel

/// Web·Android 셸이 같이 쓰는 피처 뷰 팩토리(ADR-0048). 피처 화면은 모두 범용 채널 화면이라 피처·플랫폼별 클래스가 없다.
/// 채널 화면은 코덱(bridge-gen 생성물)을 가진 조립 쪽이 만들어 넘긴다.
@MainActor
public final class TodoChannelViewFactory: LoggedOutViewFactory, LoggedInViewFactory, TodoListViewFactory, TodoDetailViewFactory {
    public typealias ScreenMaker<State, Action> = @MainActor () -> ChannelScreen<State, Action>

    private let loggedOut: ScreenMaker<LoggedOutViewState, LoggedOutViewAction>
    private let loggedIn: ScreenMaker<LoggedInViewState, LoggedInViewAction>
    private let todoList: ScreenMaker<TodoListViewState, TodoListViewAction>
    private let todoDetail: ScreenMaker<TodoDetailViewState, TodoDetailViewAction>

    public init(
        loggedOut: @escaping ScreenMaker<LoggedOutViewState, LoggedOutViewAction>,
        loggedIn: @escaping ScreenMaker<LoggedInViewState, LoggedInViewAction>,
        todoList: @escaping ScreenMaker<TodoListViewState, TodoListViewAction>,
        todoDetail: @escaping ScreenMaker<TodoDetailViewState, TodoDetailViewAction>
    ) {
        self.loggedOut = loggedOut
        self.loggedIn = loggedIn
        self.todoList = todoList
        self.todoDetail = todoDetail
    }

    public func makeLoggedOutView() -> any LoggedOutViewContract {
        StateChannelViewControllable(channelScreen: loggedOut())
    }

    public func makeLoggedInView() -> any LoggedInViewContract {
        SlotChannelViewControllable<LoggedInViewState, LoggedInViewAction, LoggedInSlot>(channelScreen: loggedIn())
    }

    public func makeTodoListView() -> any TodoListViewContract {
        StateChannelViewControllable(channelScreen: todoList())
    }

    public func makeTodoDetailView() -> any TodoDetailViewContract {
        StateChannelViewControllable(channelScreen: todoDetail())
    }
}
