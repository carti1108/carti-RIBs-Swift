import FeatureTodoDetailInterface
import RIBs
import TodoDomain

public final class TodoDetailBuilder: Builder<any TodoDetailDependency>, TodoDetailBuildable {
    private let viewFactory: any TodoDetailViewFactory

    public init(dependency: any TodoDetailDependency, viewFactory: any TodoDetailViewFactory) {
        self.viewFactory = viewFactory
        super.init(dependency: dependency)
    }

    public func build(listener: any TodoDetailListener, todoID: Int64) -> (any TodoDetailRouting)? {
        guard dependency.getTodoUseCase.execute(id: todoID) != nil else { return nil }
        let view = viewFactory.makeTodoDetailView()
        let interactor = TodoDetailInteractor(
            presenter: view,
            todoID: todoID,
            getTodo: dependency.getTodoUseCase,
            toggleTodo: dependency.toggleTodoUseCase,
            listener: listener
        )
        return TodoDetailRouter(interactor: interactor, viewController: view, todoID: todoID)
    }
}

/// 완료 표시를 바꾸면 저장소를 거쳐 목록에도 반영된다.
final class TodoDetailInteractor: PresentableInteractor<any TodoDetailPresentable>, TodoDetailPresentableListener {
    private let todoID: Int64
    private let getTodo: any GetTodoUseCase
    private let toggleTodo: any ToggleTodoUseCase
    private weak var listener: (any TodoDetailListener)?

    init(
        presenter: any TodoDetailPresentable,
        todoID: Int64,
        getTodo: any GetTodoUseCase,
        toggleTodo: any ToggleTodoUseCase,
        listener: any TodoDetailListener
    ) {
        self.todoID = todoID
        self.getTodo = getTodo
        self.toggleTodo = toggleTodo
        self.listener = listener
        super.init(presenter: presenter)
    }

    override func didBecomeActive() {
        presenter.listener = self
        render()
    }

    override func willResignActive() {
        presenter.listener = nil
    }

    func handle(_ action: TodoDetailViewAction) {
        switch action {
        case .toggleDoneTapped:
            _ = toggleTodo.execute(id: todoID)
            render()
        case .backTapped:
            listener?.didRequestCloseDetail()
        case .titleCopied(let succeeded):
            render(notice: succeeded ? Self.copiedNotice : Self.copyFailedNotice)
        }
    }

    static let copiedNotice = "제목을 복사했습니다"
    static let copyFailedNotice = "제목을 복사하지 못했습니다"

    /// 결과 문구는 그 결과를 낸 동작 뒤 한 번만 보인다. 다른 동작으로 다시 그리면 지운다.
    private func render(notice: String? = nil) {
        guard let todo = getTodo.execute(id: todoID) else {
            preconditionFailure("Todo \(todoID) disappeared while its detail was open")
        }
        presenter.render(TodoDetailViewState(title: todo.title, isDone: todo.isDone, notice: notice))
    }
}

final class TodoDetailRouter: ViewableRouter<TodoDetailInteractor, any TodoDetailViewControllable>, TodoDetailRouting {
    let todoID: Int64

    init(interactor: TodoDetailInteractor, viewController: any TodoDetailViewControllable, todoID: Int64) {
        self.todoID = todoID
        super.init(interactor: interactor, viewController: viewController)
    }
}
