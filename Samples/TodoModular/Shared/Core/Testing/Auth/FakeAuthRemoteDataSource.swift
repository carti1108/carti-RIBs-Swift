import AuthData
import AuthDomain

/// 응답 시점을 테스트가 정하는 로그인 원격 저장소. 시그니처가 같은 `AuthRepository`도 따르므로
/// 화면 테스트는 `SignInUseCaseImpl(repository:)`에, 앱 테스트는 앱의 원격 저장소 자리에 넣는다.
@MainActor
public final class FakeAuthRemoteDataSource: AuthRemoteDataSource, AuthRepository {
    public private(set) var requests: [String] = []
    public private(set) var wasCancelled = false
    private var pending: CheckedContinuation<AuthResult?, Never>?

    public init() {}

    public func signIn(userName: String) async throws(CancellationError) -> AuthResult {
        requests.append(userName)
        let result = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                pending = continuation
            }
        } onCancel: {
            Task { @MainActor in self.finish(nil) }
        }
        guard let result else {
            wasCancelled = true
            throw CancellationError()
        }
        return result
    }

    public func respond(_ result: AuthResult) { finish(result) }

    private func finish(_ result: AuthResult?) {
        let continuation = pending
        pending = nil
        continuation?.resume(returning: result)
    }
}
