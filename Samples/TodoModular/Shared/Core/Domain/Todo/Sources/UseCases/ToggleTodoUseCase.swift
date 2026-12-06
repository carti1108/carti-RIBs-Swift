/// 완료 표시를 뒤집는다. 바뀐 할 일을 돌려주고, 없는 id면 nil.
@MainActor
public protocol ToggleTodoUseCase {
    func execute(id: Int64) -> Todo?
}

@MainActor
public struct ToggleTodoUseCaseImpl: ToggleTodoUseCase {
    private let repository: any TodoRepository

    public init(repository: any TodoRepository) {
        self.repository = repository
    }

    public func execute(id: Int64) -> Todo? {
        repository.toggleTodo(id: id)
    }
}
