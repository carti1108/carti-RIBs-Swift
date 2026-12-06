import TodoDomain

/// 메모리에 목록을 두는 저장소. 불러오기 응답 시점은 테스트가 정한다(`respond`).
/// `todos`를 주면 이미 불러온 저장소로 시작하고, nil이면 불러오기 전 상태로 시작한다.
@MainActor
public final class FakeTodoRepository: TodoRepository {
    public private(set) var fetchRequests = 0
    public private(set) var fetchCancellations = 0
    public private(set) var todos: [Todo]? {
        didSet {
            guard let todos else { return }
            continuations.values.forEach { $0.yield(todos) }
        }
    }
    private var pendingDoneIDs: [Int64] = []
    private var pending: CheckedContinuation<Result<[Todo], TodoError>, Never>?
    private var continuations: [UInt64: AsyncStream<[Todo]>.Continuation] = [:]
    private var nextContinuationID: UInt64 = 0

    public init(todos: [Todo]? = Todo.samples) {
        self.todos = todos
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
        fetchRequests += 1
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { pending = $0 }
        } onCancel: {
            Task { @MainActor in
                guard self.pending != nil else { return }
                self.fetchCancellations += 1
                self.respond(.failure(.cancelled))
            }
        }
        let loaded = try result.get()
        // `TodoRepositoryImpl`처럼 취소된 뒤 도착한 응답은 저장하지 않는다.
        guard !Task.isCancelled else { throw .cancelled }
        let next = pendingDoneIDs.isEmpty ? loaded : loaded.markingDone(pendingDoneIDs)
        pendingDoneIDs = []
        todos = next
        return next
    }

    /// 기다리는 `fetchTodos`에 답한다.
    public func respond(_ result: Result<[Todo], TodoError>) {
        let continuation = pending
        pending = nil
        continuation?.resume(returning: result)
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
