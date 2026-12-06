/// 저장 상태에서 되살린 완료 표시를 입힌다. 불러오기 전이면 불러올 때 입힌다.
@MainActor
public protocol RestoreDoneTodosUseCase {
    func execute(ids: [Int64])
}

@MainActor
public struct RestoreDoneTodosUseCaseImpl: RestoreDoneTodosUseCase {
    private let repository: any TodoRepository

    public init(repository: any TodoRepository) {
        self.repository = repository
    }

    public func execute(ids: [Int64]) {
        repository.restoreDoneTodos(ids: ids)
    }
}
