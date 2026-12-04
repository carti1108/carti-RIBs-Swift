import FeatureLoggedInInterface
import FeatureLoggedOutInterface
import FeatureTodoDetailInterface
import FeatureTodoListInterface
import RIBs
import RIBsAndroid
import TodoAndroidSupport
import TodoAppRoot
import TodoChannelViews
import TodoCore

extension HostRootScreen: RootViewControllable {}

/// 전체 앱의 뷰 팩토리. 피처 화면은 Web과 같은 범용 채널 화면 팩토리가 만든다(ADR-0048).
@MainActor
final class AndroidAppViewFactory: TodoAppViewFactory {
    private let renderer: AndroidRenderer
    private let features: TodoChannelViewFactory

    init(renderer: AndroidRenderer, features: TodoChannelViewFactory) {
        self.renderer = renderer
        self.features = features
    }

    func makeRootView() -> HostRootScreen { HostRootScreen(renderer: renderer) }
    func makeLoggedOutView() -> any LoggedOutViewContract { features.makeLoggedOutView() }
    func makeLoggedInView() -> any LoggedInViewContract { features.makeLoggedInView() }
    func makeTodoListView() -> any TodoListViewContract { features.makeTodoListView() }
    func makeTodoDetailView() -> any TodoDetailViewContract { features.makeTodoDetailView() }
}

/// 전체 앱. `TodoAppRoot`의 `TodoApp`을 Android 렌더러에 붙인다.
@MainActor
public final class TodoAppController: RibController {
    private let stack: RenderStack
    private let app: TodoApp<AndroidAppViewFactory>

    /// `todoRepository`를 주지 않으면 앱 안의 샘플 서버를 쓴다(ADR-0032).
    /// 피처 화면은 앱 채널(ADR-0037)로 그린다. 채널 화면 팩토리는 코덱을 가진 브리지 층이 만들어 `features`로 준다.
    public init(
        authService: any AuthService,
        todoRepository: (any TodoRepository)? = nil,
        clock: any TodoClock = TaskSleepClock(),
        features: TodoChannelViewFactory,
        sink: @escaping (String) -> Void
    ) {
        stack = RenderStack(sink: sink)
        app = TodoApp(
            viewFactory: AndroidAppViewFactory(renderer: stack.renderer, features: features),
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

    public func handleBackPress() -> Bool { app.handleBackPress() }
    public func saveState() -> String? { app.saveState() }
    public func stop() { app.stop() }
    public var encodedTree: String { stack.renderer.encodedTree }
}
