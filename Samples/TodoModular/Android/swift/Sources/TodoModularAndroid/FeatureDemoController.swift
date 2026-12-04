import FeatureLoggedIn
import FeatureLoggedInInterface
import FeatureLoggedInTesting
import FeatureLoggedOut
import FeatureLoggedOutInterface
import FeatureTodoDetail
import FeatureTodoDetailInterface
import FeatureTodoDetailTesting
import FeatureTodoList
import FeatureTodoListInterface
import FeatureTodoListTesting
import RIBs
import RIBsAndroid
import TodoAndroidSupport
import TodoChannelViews
import TodoCore
import TodoCoreTesting

/// 단독 실행 앱이 띄울 수 있는 피처. Kotlin demo 모듈이 이 문자열로 고른다.
public enum DemoFeature: String, CaseIterable, Sendable {
    case loggedOut, loggedIn, todoList, todoDetail
}

/// 피처 하나만 띄운다(iOS `FeatureXxxExample`과 같은 역할). 부모는 `TestParentRouter`가 맡고,
/// 부모에게 갈 이벤트는 루트 화면의 `event`로 보여 준다. 자식 피처는 가짜 의존성으로 만든 실제 피처를 붙인다(ADR-0041).
@MainActor
public final class FeatureDemoController: RibController {
    private let feature: DemoFeature
    public let authService: any AuthService
    private let clock: any TodoClock
    private let stack: RenderStack
    private let features: TodoChannelViewFactory
    private let root: HostRootScreen
    private let parent = TestParentRouter()
    private var router: (any ViewableRouting)?

    public init(
        feature: DemoFeature,
        authService: any AuthService,
        clock: any TodoClock = TaskSleepClock(),
        features: TodoChannelViewFactory,
        sink: @escaping (String) -> Void
    ) {
        self.feature = feature
        self.authService = authService
        self.clock = clock
        self.features = features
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
            return LoggedOutBuilder(dependency: self, viewFactory: features)
                .build(listener: self)
        case .loggedIn:
            let todoStore = TodoStore()
            let dependency = FakeLoggedInDependency(
                clock: clock,
                listBuilder: TodoListBuilder(dependency: FakeTodoListDependency(todoStore: todoStore), viewFactory: features),
                detailBuilder: TodoDetailBuilder(dependency: FakeTodoDetailDependency(todoStore: todoStore), viewFactory: features)
            )
            return LoggedInBuilder(dependency: dependency, viewFactory: features)
                .build(listener: self, userName: "demo")
        case .todoList:
            return TodoListBuilder(dependency: todoListDependency, viewFactory: features)
                .build(listener: self)
        case .todoDetail:
            let dependency = FakeTodoDetailDependency()
            guard let firstID = dependency.todoStore.todos.first?.id,
                  let child = TodoDetailBuilder(dependency: dependency, viewFactory: features)
                      .build(listener: self, todoID: firstID)
            else { preconditionFailure("sample store should contain at least one todo") }
            return child
        }
    }

    private lazy var todoListDependency = FakeTodoListDependency()
}

extension FeatureDemoController: LoggedOutDependency {}

extension FeatureDemoController: LoggedOutListener, LoggedInListener, TodoListListener, TodoDetailListener {
    public func didLogin(userName: String) { root.showEvent("didLogin(userName: \(userName))") }
    public func didRequestLogout() { root.showEvent("didRequestLogout()") }

    /// 선택한 항목을 토글해 목록 갱신까지 보여 준다.
    public func didSelectTodo(id: Int64) {
        root.showEvent("didSelectTodo(id: \(id))")
        todoListDependency.todoStore.toggle(id)
    }

    public func didRequireSignIn() { root.showEvent("didRequireSignIn()") }

    public func didRequestCloseDetail() { root.showEvent("didRequestCloseDetail()") }
}
