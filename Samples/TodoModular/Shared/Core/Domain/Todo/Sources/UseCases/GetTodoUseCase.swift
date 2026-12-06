/// 할 일 하나. 없거나 아직 불러오지 않았으면 nil.
@MainActor
public protocol GetTodoUseCase {
    func execute(id: Int64) -> Todo?
}

@MainActor
public struct GetTodoUseCaseImpl: GetTodoUseCase {
    private let repository: any TodoRepository

    public init(repository: any TodoRepository) {
        self.repository = repository
    }

    public func execute(id: Int64) -> Todo? {
        repository.todos?.first { $0.id == id }
    }
}
