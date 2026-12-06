import AuthData
import AuthDomain
import AuthInfrastructure
import FeatureLoggedIn
import FeatureLoggedInAndroid
import FeatureLoggedInInterface
import FeatureLoggedInTesting
import FeatureLoggedOut
import FeatureLoggedOutAndroid
import FeatureLoggedOutInterface
import FeatureTodoDetail
import FeatureTodoDetailAndroid
import FeatureTodoDetailInterface
import FeatureTodoDetailTesting
import FeatureTodoList
import FeatureTodoListAndroid
import FeatureTodoListInterface
import FeatureTodoListTesting
import PresentationCommonTesting
import RIBs
import RIBsAndroid
import TimeInfrastructure
import TodoAndroidSupport
import TodoTesting

/// 단독 실행 앱이 띄울 수 있는 피처. Kotlin demo 모듈이 이 문자열로 고른다.
public enum DemoFeature: String, CaseIterable, Sendable {
    case loggedOut, loggedIn, todoList, todoDetail
}

/// 피처 하나만 띄운다(iOS `FeatureXxxExample`과 같은 역할). 부모는 `TestParentRouter`가 맡고,
/// 부모에게 갈 이벤트는 루트 화면의 `event`로 보여 준다. 자식 피처는 가짜 의존성으로 만든 실제 피처를 붙인다(ADR-0041).
@MainActor
public final class FeatureDemoController: RibController {
    private let feature: DemoFeature
    private let authRemoteDataSource: any AuthRemoteDataSource
    private let clock: any SleepClock
    private let stack: RenderStack
    private let channelScreens: AndroidChannelScreens
    private let root: HostRootScreen
    private let parent = TestParentRouter()
    private var router: (any ViewableRouting)?

    public init(
        feature: DemoFeature,
        authRemoteDataSource: any AuthRemoteDataSource,
        clock: any SleepClock = TaskSleepClock(),
        channelScreens: AndroidChannelScreens,
        sink: @escaping (String) -> Void
    ) {
        self.feature = feature
        self.authRemoteDataSource = authRemoteDataSource
        self.clock = clock
        self.channelScreens = channelScreens
        stack = RenderStack(sink: sink)
        root = HostRootScreen(renderer: stack.renderer)
    }

    /// 단독 실행은 상태를 되살리지 않는다.
    @discardableResult
    public func start(savedState: String?) -> Bool {
        precondition(router == nil, "FeatureDemoController.start called twice without stop")
        stack.host.show(root)
        let child = build()
        parent.attach(child)
        root.showScreen(child.viewControllable)
        router = child
        return false
    }

    public func handleBackPress() -> Bool {
        (router as? any LoggedInRouting)?.handleBackPress() ?? false
    }

    public func saveState() -> String? { nil }

    public func stop() {
        guard let child = router else { return }
        parent.detach(child)
        root.hideScreen(child.viewControllable)
        stack.host.hide(root)
        router = nil
    }

    public var encodedTree: String { stack.renderer.encodedTree }

    private func build() -> any ViewableRouting {
        switch feature {
        case .loggedOut:
            return LoggedOutBuilder(dependency: self, viewFactory: LoggedOutAndroidViewFactory(makeChannelScreen: channelScreens.loggedOut))
                .build(listener: self)
        case .loggedIn:
            let repository = FakeTodoRepository()
            let dependency = FakeLoggedInDependency(
                observeSessionTimeUseCase: ObserveSessionTimeUseCaseImpl(clock: SessionClockImpl(clock: clock)),
                listBuilder: TodoListBuilder(dependency: FakeTodoListDependency(repository: repository), viewFactory: todoListViewFactory),
                detailBuilder: TodoDetailBuilder(dependency: FakeTodoDetailDependency(repository: repository), viewFactory: todoDetailViewFactory),
                todoRepository: repository
            )
            return LoggedInBuilder(dependency: dependency, viewFactory: LoggedInAndroidViewFactory(makeChannelScreen: channelScreens.loggedIn))
                .build(listener: self, userName: "demo")
        case .todoList:
            return TodoListBuilder(dependency: todoListDependency, viewFactory: todoListViewFactory)
                .build(listener: self)
        case .todoDetail:
            let dependency = FakeTodoDetailDependency()
            guard let firstID = dependency.repository.todos?.first?.id,
                  let child = TodoDetailBuilder(dependency: dependency, viewFactory: todoDetailViewFactory)
                      .build(listener: self, todoID: firstID)
            else { preconditionFailure("sample store should contain at least one todo") }
            return child
        }
    }

    private var todoListViewFactory: TodoListAndroidViewFactory {
        TodoListAndroidViewFactory(makeChannelScreen: channelScreens.todoList)
    }

    private var todoDetailViewFactory: TodoDetailAndroidViewFactory {
        TodoDetailAndroidViewFactory(makeChannelScreen: channelScreens.todoDetail)
    }

    private lazy var todoListDependency = FakeTodoListDependency()
}

extension FeatureDemoController: LoggedOutDependency {
    public var signInUseCase: any SignInUseCase {
        SignInUseCaseImpl(repository: AuthRepositoryImpl(remote: authRemoteDataSource))
    }
}

extension FeatureDemoController: LoggedOutListener, LoggedInListener, TodoListListener, TodoDetailListener {
    public func didLogin(userName: String) { root.showEvent("didLogin(userName: \(userName))") }
    public func didRequestLogout() { root.showEvent("didRequestLogout()") }

    /// 선택한 항목을 토글해 목록 갱신까지 보여 준다.
    public func didSelectTodo(id: Int64) {
        root.showEvent("didSelectTodo(id: \(id))")
        _ = todoListDependency.repository.toggleTodo(id: id)
    }

    public func didRequireSignIn() { root.showEvent("didRequireSignIn()") }

    public func didRequestCloseDetail() { root.showEvent("didRequestCloseDetail()") }
}
