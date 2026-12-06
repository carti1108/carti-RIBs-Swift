import AuthData
import AuthDomain
import AuthInfrastructure
import FeatureLoggedIn
import FeatureLoggedInInterface
import FeatureLoggedInTesting
import FeatureLoggedInWeb
import FeatureLoggedOut
import FeatureLoggedOutInterface
import FeatureLoggedOutWeb
import FeatureTodoDetail
import FeatureTodoDetailInterface
import FeatureTodoDetailTesting
import FeatureTodoDetailWeb
import FeatureTodoList
import FeatureTodoListInterface
import FeatureTodoListTesting
import FeatureTodoListWeb
import PresentationCommonTesting
import RIBs
import TodoTesting
import TodoWebSupport

/// 피처 하나만 띄운다(iOS `FeatureXxxExample`, Android `feature/<f>/demo`와 같은 역할).
/// 부모는 `TestParentRouter`가 맡고, 부모에게 갈 이벤트는 루트 화면의 `#demoEvent`에 보여 준다.
/// 자식 피처는 가짜 의존성으로 만든 실제 피처를 붙인다(채널 화면 트리, ADR-0041). 상태는 되살리지 않는다.
@MainActor
final class FeatureDemo: LoggedOutDependency {
    private static var current: FeatureDemo?

    let signInUseCase: any SignInUseCase = SignInUseCaseImpl(
        repository: AuthRepositoryImpl(remote: DelayedAuthRemoteDataSource(delay: Page.loginDelay()))
    )
    private let root = HostRootScreen()
    private let parent = TestParentRouter()
    private lazy var todoListDependency = FakeTodoListDependency()
    private var router: (any ViewableRouting)?

    static func start(_ build: (FeatureDemo) -> any ViewableRouting) {
        precondition(current == nil, "a feature demo is already running")
        let demo = FeatureDemo()
        let child = build(demo)
        demo.parent.attach(child)
        demo.root.showScreen(child.viewControllable)
        demo.router = child
        current = demo
    }

    func loggedOut(_ viewFactory: LoggedOutWebViewFactory) -> any ViewableRouting {
        LoggedOutBuilder(dependency: self, viewFactory: viewFactory).build(listener: self)
    }

    func loggedIn(
        _ viewFactory: LoggedInWebViewFactory,
        todoList: TodoListWebViewFactory,
        todoDetail: TodoDetailWebViewFactory
    ) -> any ViewableRouting {
        let repository = FakeTodoRepository()
        let dependency = FakeLoggedInDependency(
            observeSessionTimeUseCase: ObserveSessionTimeUseCaseImpl(clock: SessionClockImpl()),
            listBuilder: TodoListBuilder(dependency: FakeTodoListDependency(repository: repository), viewFactory: todoList),
            detailBuilder: TodoDetailBuilder(dependency: FakeTodoDetailDependency(repository: repository), viewFactory: todoDetail),
            todoRepository: repository
        )
        return LoggedInBuilder(dependency: dependency, viewFactory: viewFactory).build(listener: self, userName: "demo")
    }

    func todoList(_ viewFactory: TodoListWebViewFactory) -> any ViewableRouting {
        TodoListBuilder(dependency: todoListDependency, viewFactory: viewFactory).build(listener: self)
    }

    func todoDetail(_ viewFactory: TodoDetailWebViewFactory) -> any ViewableRouting {
        let dependency = FakeTodoDetailDependency()
        guard let firstID = dependency.repository.todos?.first?.id,
              let child = TodoDetailBuilder(dependency: dependency, viewFactory: viewFactory)
                  .build(listener: self, todoID: firstID)
        else { preconditionFailure("sample store should contain at least one todo") }
        return child
    }
}

extension FeatureDemo: LoggedOutListener, LoggedInListener, TodoListListener, TodoDetailListener {
    func didLogin(userName: String) { root.showEvent("didLogin(userName: \(userName))") }
    func didRequestLogout() { root.showEvent("didRequestLogout()") }

    /// 선택한 항목을 토글해 목록 갱신까지 보여 준다.
    func didSelectTodo(id: Int64) {
        root.showEvent("didSelectTodo(id: \(id))")
        _ = todoListDependency.repository.toggleTodo(id: id)
    }

    func didRequireSignIn() { root.showEvent("didRequireSignIn()") }

    func didRequestCloseDetail() { root.showEvent("didRequestCloseDetail()") }
}
