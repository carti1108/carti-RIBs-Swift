/// 저장소의 지금 목록. 아직 불러오지 않았으면 nil.
@MainActor
public protocol GetTodosUseCase {
    func execute() -> [Todo]?
}

@MainActor
public struct GetTodosUseCaseImpl: GetTodosUseCase {
    private let repository: any TodoRepository

    public init(repository: any TodoRepository) {
        self.repository = repository
    }

    public func execute() -> [Todo]? {
        repository.todos
    }
}
