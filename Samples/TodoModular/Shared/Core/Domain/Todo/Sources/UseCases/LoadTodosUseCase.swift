/// 원격에서 목록을 받아 저장소를 채운다.
@MainActor
public protocol LoadTodosUseCase {
    func execute() async throws(TodoError) -> [Todo]
}

@MainActor
public struct LoadTodosUseCaseImpl: LoadTodosUseCase {
    private let repository: any TodoRepository

    public init(repository: any TodoRepository) {
        self.repository = repository
    }

    public func execute() async throws(TodoError) -> [Todo] {
        try await repository.fetchTodos()
    }
}
