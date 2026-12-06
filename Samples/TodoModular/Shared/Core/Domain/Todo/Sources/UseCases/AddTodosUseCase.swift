/// 제목마다 할 일을 끝에 더하고 더한 항목을 돌려준다. 불러온 뒤에만 부른다.
@MainActor
public protocol AddTodosUseCase {
    func execute(titles: [String]) -> [Todo]
}

@MainActor
public struct AddTodosUseCaseImpl: AddTodosUseCase {
    private let repository: any TodoRepository

    public init(repository: any TodoRepository) {
        self.repository = repository
    }

    public func execute(titles: [String]) -> [Todo] {
        repository.addTodos(titles: titles)
    }
}
