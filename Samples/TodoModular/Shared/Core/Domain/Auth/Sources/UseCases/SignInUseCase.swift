/// 이름으로 로그인한다. 호출한 Task가 취소되면 `CancellationError`를 던진다.
@MainActor
public protocol SignInUseCase {
    func execute(userName: String) async throws(CancellationError) -> AuthResult
}

@MainActor
public struct SignInUseCaseImpl: SignInUseCase {
    private let repository: any AuthRepository

    public init(repository: any AuthRepository) {
        self.repository = repository
    }

    public func execute(userName: String) async throws(CancellationError) -> AuthResult {
        try await repository.signIn(userName: userName)
    }
}
