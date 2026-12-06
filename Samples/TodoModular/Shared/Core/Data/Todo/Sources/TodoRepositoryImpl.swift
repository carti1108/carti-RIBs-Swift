import TodoDomain

/// 불러온 목록을 캐시로 들고 있는 저장소. 수명은 이 인스턴스를 만든 RIB을 따른다.
/// 앱은 LoggedIn을 붙일 때마다 새로 만들고, LoggedIn Component가 `shared`로 목록과 상세에 나눠 준다(ADR-0049).
@MainActor
public final class TodoRepositoryImpl: TodoRepository {
    private let remote: any TodoRemoteDataSource
    public private(set) var todos: [Todo]? {
        didSet {
            guard let todos else { return }
            continuations.values.forEach { $0.yield(todos) }
        }
    }
    /// 불러오기 전에 복원된 완료 표시. `fetchTodos`가 목록에 입힌다.
    private var pendingDoneIDs: [Int64] = []
    private var continuations: [UInt64: AsyncStream<[Todo]>.Continuation] = [:]
    private var nextContinuationID: UInt64 = 0

    public init(remote: any TodoRemoteDataSource) {
        self.remote = remote
        todos = nil
    }

    public func todoUpdates() -> AsyncStream<[Todo]> {
        AsyncStream { continuation in
            if let todos { continuation.yield(todos) }
            let id = nextContinuationID
            nextContinuationID += 1
            continuations[id] = continuation
            continuation.onTermination = { [weak self] _ in
                Task { @MainActor in self?.continuations[id] = nil }
            }
        }
    }

    public func fetchTodos() async throws(TodoError) -> [Todo] {
        let loaded = try await remote.fetchTodos().map { $0.toEntity() }
        // 취소된 뒤 도착한 응답은 저장하지 않는다. 다시 붙은 화면이 처음부터 불러온다.
        guard !Task.isCancelled else { throw .cancelled }
        let next = pendingDoneIDs.isEmpty ? loaded : loaded.markingDone(pendingDoneIDs)
        pendingDoneIDs = []
        todos = next
        return next
    }

    public func toggleTodo(id: Int64) -> Todo? {
        guard let todos, let todo = todos.first(where: { $0.id == id }) else { return nil }
        let toggled = todo.with(isDone: !todo.isDone)
        self.todos = todos.map { $0.id == id ? toggled : $0 }
        return toggled
    }

    public func addTodos(titles: [String]) -> [Todo] {
        guard let todos else { preconditionFailure("addTodos called before the todos were loaded") }
        let added = todos.newTodos(titles: titles)
        self.todos = todos + added
        return added
    }

    public var doneTodoIDs: [Int64] { todos.map { $0.filter(\.isDone).map(\.id) } ?? pendingDoneIDs }

    public func restoreDoneTodos(ids: [Int64]) {
        guard let todos else {
            pendingDoneIDs = ids
            return
        }
        self.todos = todos.markingDone(ids)
    }
}
