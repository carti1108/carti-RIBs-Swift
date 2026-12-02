import FeatureLoggedInAndroid
import FeatureLoggedInInterface
import FeatureLoggedOutAndroid
import FeatureLoggedOutInterface
import FeatureTodoDetailAndroid
import FeatureTodoDetailInterface
import FeatureTodoListAndroid
import FeatureTodoListInterface
import RIBs
import RIBsAndroid
import TodoAndroidSupport
import TodoAppRoot
import TodoCore

extension HostRootScreen: RootViewControllable {}

/// 피처별 Android 뷰 팩토리를 모아 `TodoAppViewFactory`를 채운다. 피처 화면 모듈을 모두 아는 곳은 여기뿐이다.
@MainActor
final class AndroidAppViewFactory: TodoAppViewFactory {
    private let context: ScreenContext
    private let loggedOut: LoggedOutAndroidViewFactory
    private let loggedIn: LoggedInAndroidViewFactory
    private let todoList: TodoListAndroidViewFactory
    private let todoDetail: TodoDetailAndroidViewFactory

    init(context: ScreenContext, channelScreens: AndroidChannelScreens) {
        self.context = context
        loggedOut = LoggedOutAndroidViewFactory(context: context, makeChannelScreen: channelScreens.loggedOut)
        loggedIn = LoggedInAndroidViewFactory(context: context, makeChannelScreen: channelScreens.loggedIn)
        todoList = TodoListAndroidViewFactory(context: context, makeChannelScreen: channelScreens.todoList)
        todoDetail = TodoDetailAndroidViewFactory(context: context, makeChannelScreen: channelScreens.todoDetail)
    }

    func makeRootView() -> HostRootScreen { HostRootScreen(context: context) }
    func makeLoggedOutView() -> any LoggedOutViewContract { loggedOut.makeLoggedOutView() }
    func makeLoggedInView() -> any LoggedInViewContract { loggedIn.makeLoggedInView() }
    func makeTodoListView() -> any TodoListViewContract { todoList.makeTodoListView() }
    func makeTodoDetailView() -> any TodoDetailViewContract { todoDetail.makeTodoDetailView() }
}

/// 전체 앱. `TodoAppRoot`의 `TodoApp`을 Android 렌더러에 붙인다.
@MainActor
public final class TodoAppController: RibController {
    private let stack: RenderStack
    private let app: TodoApp<AndroidAppViewFactory>

    /// `todoRepository`를 주지 않으면 앱 안의 샘플 서버를 쓴다(ADR-0032).
    /// 피처 화면은 앱 채널(ADR-0037)로 그린다. 채널 화면은 코덱을 가진 브리지 층이 `channelScreens`로 만든다.
    public init(
        authService: any AuthService,
        todoRepository: (any TodoRepository)? = nil,
        clock: any TodoClock = TaskSleepClock(),
        channelScreens: AndroidChannelScreens,
        sink: @escaping (String) -> Void
    ) {
        stack = RenderStack(sink: sink)
        app = TodoApp(
            viewFactory: AndroidAppViewFactory(context: stack.context, channelScreens: channelScreens),
            authService: authService,
            todoRepository: todoRepository,
            clock: clock
        )
    }

    @discardableResult
    public func start(savedState: String?) -> Bool {
        do {
            try app.start(host: stack.host, savedState: savedState)
            return savedState != nil
        } catch {
            // 저장값이 깨졌으면 버리고 처음부터 시작한다. nil은 디코딩하지 않으므로 던지지 않는다.
            try? app.start(host: stack.host, savedState: nil)
            return false
        }
    }

    public func screen<Screen: AndroidScreen>(id: Int64, as type: Screen.Type) -> Screen? {
        stack.registry.screen(id: id, as: type)
    }

    public func handleBackPress() -> Bool { app.handleBackPress() }
    public func saveState() -> String? { app.saveState() }
    public func stop() { app.stop() }
    public var encodedTree: String { stack.renderer.encodedTree }
}
