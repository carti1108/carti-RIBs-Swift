import FeatureTodoListInterface
import PresentationCommonTesting
import RIBs
import TodoDomain
import TodoTesting

@MainActor
public final class FakeTodoListView: TodoListViewContract {
    public var onAction: (@MainActor (TodoListViewAction) -> Void)?
    public private(set) var states: [TodoListViewState] = []
    public var state: TodoListViewState? { states.last }

    public init() {}

    public func render(_ state: TodoListViewState) { states.append(state) }
}

@MainActor
public final class FakeTodoListViewFactory: TodoListViewFactory {
    public private(set) var views: [FakeTodoListView] = []

    public init() {}

    public func makeTodoListView() -> any TodoListViewContract {
        let view = FakeTodoListView()
        views.append(view)
        return view
    }
}

@MainActor
public final class FakeTodoListListener: TodoListListener {
    public private(set) var selectedIDs: [Int64] = []
    public private(set) var signInRequests = 0

    public init() {}

    public func didSelectTodo(id: Int64) { selectedIDs.append(id) }
    public func didRequireSignIn() { signInRequests += 1 }
}

/// 저장소 하나로 실제 UseCase를 만들어 넘기는 Dependency. 저장소는 메모리 가짜다.
@MainActor
public final class FakeTodoListDependency: TodoListDependency {
    public let repository: FakeTodoRepository

    public init(repository: FakeTodoRepository = FakeTodoRepository()) {
        self.repository = repository
    }

    public var loadTodosUseCase: any LoadTodosUseCase { LoadTodosUseCaseImpl(repository: repository) }
    public var getTodosUseCase: any GetTodosUseCase { GetTodosUseCaseImpl(repository: repository) }
    public var observeTodosUseCase: any ObserveTodosUseCase { ObserveTodosUseCaseImpl(repository: repository) }
    public var addTodosUseCase: any AddTodosUseCase { AddTodosUseCaseImpl(repository: repository) }
}

/// 부모 피처 테스트용. 빈 화면 Router를 돌려주고, 받은 리스너를 기록한다.
@MainActor
public final class FakeTodoListBuildable: TodoListBuildable {
    public private(set) var listeners: [any TodoListListener] = []
    public private(set) var views: [FakeTodoListView] = []

    public init() {}

    public func build(listener: any TodoListListener) -> any ViewableRouting {
        listeners.append(listener)
        let view = FakeTodoListView()
        views.append(view)
        return StubRouter(interactor: Interactor(), viewController: view)
    }
}
