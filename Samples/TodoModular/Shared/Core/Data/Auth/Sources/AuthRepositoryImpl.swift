import AuthDomain

/// 원격 저장소로 로그인하는 저장소. 들고 있는 상태는 없다.
@MainActor
public final class AuthRepositoryImpl: AuthRepository {
    private let remote: any AuthRemoteDataSource

    public init(remote: any AuthRemoteDataSource) {
        self.remote = remote
    }

    public func signIn(userName: String) async throws(CancellationError) -> AuthResult {
        try await remote.signIn(userName: userName)
    }
}
