import FeatureTodoListInterface
import PresentationCommon
import RIBs
import TodoDomain

public final class TodoListBuilder: Builder<any TodoListDependency>, TodoListBuildable {
    private let viewFactory: any TodoListViewFactory

    public init(dependency: any TodoListDependency, viewFactory: any TodoListViewFactory) {
        self.viewFactory = viewFactory
        super.init(dependency: dependency)
    }

    public func build(listener: any TodoListListener) -> any ViewableRouting {
        let view = viewFactory.makeTodoListView()
        let interactor = TodoListInteractor(
            presenter: view,
            loadTodos: dependency.loadTodosUseCase,
            getTodos: dependency.getTodosUseCase,
            observeTodos: dependency.observeTodosUseCase,
            addTodos: dependency.addTodosUseCase,
            listener: listener
        )
        return ViewableRouter<TodoListInteractor, any TodoListViewControllable>(
            interactor: interactor, viewController: view
        )
    }
}

extension TodoRowViewState {
    init(_ todo: Todo) {
        self.init(id: todo.id, title: todo.title, isDone: todo.isDone)
    }
}

/// 저장소의 목록을 구독해 뷰를 갱신한다. 저장소가 비어 있으면 원격에서 불러와 채운다(ADR-0048).
/// 구독과 불러오기는 활성 구간에서만 돈다.
final class TodoListInteractor: PresentableInteractor<any TodoListPresentable>, TodoListPresentableListener {
    static let loadError = "할 일을 불러오지 못했습니다"

    private let loadTodos: any LoadTodosUseCase
    private let getTodos: any GetTodosUseCase
    private let observeTodos: any ObserveTodosUseCase
    private let addTodos: any AddTodosUseCase
    private weak var listener: (any TodoListListener)?
    private var viewState = TodoListViewState()

    init(
        presenter: any TodoListPresentable,
        loadTodos: any LoadTodosUseCase,
        getTodos: any GetTodosUseCase,
        observeTodos: any ObserveTodosUseCase,
        addTodos: any AddTodosUseCase,
        listener: any TodoListListener
    ) {
        self.loadTodos = loadTodos
        self.getTodos = getTodos
        self.observeTodos = observeTodos
        self.addTodos = addTodos
        self.listener = listener
        super.init(presenter: presenter)
    }

    private var isLoaded: Bool { getTodos.execute() != nil }

    override func didBecomeActive() {
        presenter.listener = self
        let updates = observeTodos.execute()
        startTask { [weak self] in
            for await todos in updates {
                self?.update { $0.todos = todos.map(TodoRowViewState.init) }
            }
        }
        if !isLoaded { load() }
    }

    override func willResignActive() {
        presenter.listener = nil
        // 취소된 요청이 남긴 로딩 표시를 지운다(ADR-0025).
        update { $0.isLoading = false }
    }

    func handle(_ action: TodoListViewAction) {
        switch action {
        case .todoTapped(let id): listener?.didSelectTodo(id: id)
        case .retryTapped:
            guard isActive, !viewState.isLoading, !isLoaded else { return }
            load()
        case .fileReceived(let name, let text):
            importTodos(from: text, fileName: name)
        }
    }

    /// 파일 한 번에 더하는 할 일의 상한. 파일 내용은 사용자가 고른 외부 입력이라 크기를 공유 코드가 막는다.
    static let maxImportedTodos = 100

    /// 줄마다 앞뒤 공백을 지우고 빈 줄을 건너뛴다. 불러오기 전에는 더하지 않는다. 뒤이어 불러온 목록이 덮어쓰기 때문이다.
    private func importTodos(from text: String, fileName: String) {
        guard isLoaded else {
            update { $0.notice = "목록을 불러온 뒤에 추가할 수 있습니다" }
            return
        }
        let titles = text.split(whereSeparator: \.isNewline)
            .map { line in String(line.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed()) }
            .filter { !$0.isEmpty }
        guard !titles.isEmpty else {
            update { $0.notice = "\(fileName)에 추가할 줄이 없습니다" }
            return
        }
        let added = addTodos.execute(titles: Array(titles.prefix(Self.maxImportedTodos)))
        let skipped = titles.count - added.count
        let rows = (getTodos.execute() ?? []).map(TodoRowViewState.init)
        update {
            $0.todos = rows
            $0.notice = "\(fileName)에서 \(added.count)개를 추가했습니다" + (skipped > 0 ? ". 나머지 \(skipped)줄은 넘겼습니다" : "")
        }
    }

    private func load() {
        update {
            $0.isLoading = true
            $0.errorMessage = nil
        }
        startTask { [weak self, loadTodos] in
            do throws(TodoError) {
                let loaded = try await loadTodos.execute()
                // 떼인 뒤에 도착한 응답은 버린다. 다시 붙으면 처음부터 불러온다.
                guard !Task.isCancelled else { return }
                // 저장소가 복원된 완료 표시를 입힌 목록을 로딩 해제와 한 번에 그린다.
                // 저장소가 뒤이어 보내는 같은 목록은 다시 그리지 않는다.
                let rows = loaded.map(TodoRowViewState.init)
                self?.update {
                    $0.isLoading = false
                    $0.todos = rows
                }
            } catch {
                switch error {
                case .cancelled: return
                case .unavailable:
                    guard !Task.isCancelled else { return }
                    self?.update {
                        $0.isLoading = false
                        $0.errorMessage = Self.loadError
                    }
                case .unauthorized:
                    // 다시 시도해도 같은 결과라 다시 시도 문구를 띄우지 않고 부모에게 넘긴다.
                    guard !Task.isCancelled else { return }
                    self?.update { $0.isLoading = false }
                    self?.listener?.didRequireSignIn()
                }
            }
        }
    }

    /// 상태가 실제로 바뀌었을 때만 그린다.
    private func update(_ change: (inout TodoListViewState) -> Void) {
        var next = viewState
        change(&next)
        guard next != viewState else { return }
        viewState = next
        presenter.render(next)
    }
}
