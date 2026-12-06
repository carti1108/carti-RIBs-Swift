import TodoData
import TodoDomain

/// 응답 시점을 테스트가 정하는 원격 저장소.
@MainActor
public final class FakeTodoRemoteDataSource: TodoRemoteDataSource {
    public private(set) var requests = 0
    public private(set) var cancellations = 0
    private var pending: CheckedContinuation<Result<[TodoDTO], TodoError>, Never>?

    public init() {}

    public func fetchTodos() async throws(TodoError) -> [TodoDTO] {
        requests += 1
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { pending = $0 }
        } onCancel: {
            Task { @MainActor in
                guard self.pending != nil else { return }
                self.cancellations += 1
                self.respond(.failure(.cancelled))
            }
        }
        return try result.get()
    }

    public func respond(_ result: Result<[TodoDTO], TodoError>) {
        let continuation = pending
        pending = nil
        continuation?.resume(returning: result)
    }

    /// 엔티티 목록을 DTO로 바꿔 답한다.
    public func respond(todos: [Todo]) { respond(.success(todos.map(TodoDTO.init))) }
}
