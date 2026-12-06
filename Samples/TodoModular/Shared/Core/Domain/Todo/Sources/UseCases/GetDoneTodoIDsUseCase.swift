/// 완료한 할 일 id. 상태 저장(RibState)에 쓴다.
@MainActor
public protocol GetDoneTodoIDsUseCase {
    func execute() -> [Int64]
}

@MainActor
public struct GetDoneTodoIDsUseCaseImpl: GetDoneTodoIDsUseCase {
    private let repository: any TodoRepository

    public init(repository: any TodoRepository) {
        self.repository = repository
    }

    public func execute() -> [Int64] {
        repository.doneTodoIDs
    }
}
