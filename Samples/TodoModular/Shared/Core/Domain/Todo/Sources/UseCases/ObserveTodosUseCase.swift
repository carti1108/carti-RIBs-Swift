/// 불러온 목록을 지금 것부터, 바뀔 때마다 받는다. 불러오기 전에는 보내지 않는다.
@MainActor
public protocol ObserveTodosUseCase {
    func execute() -> AsyncStream<[Todo]>
}

@MainActor
public struct ObserveTodosUseCaseImpl: ObserveTodosUseCase {
    private let repository: any TodoRepository

    public init(repository: any TodoRepository) {
        self.repository = repository
    }

    public func execute() -> AsyncStream<[Todo]> {
        repository.todoUpdates()
    }
}
