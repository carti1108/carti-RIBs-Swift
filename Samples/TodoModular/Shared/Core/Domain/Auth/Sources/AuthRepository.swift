/// 로그인 요청을 처리하는 저장소. 구현은 `AuthData`의 `AuthRepositoryImpl`이다.
@MainActor
public protocol AuthRepository: AnyObject {
    /// 호출한 Task가 취소되면 요청도 취소되고 `CancellationError`를 던진다.
    func signIn(userName: String) async throws(CancellationError) -> AuthResult
}
