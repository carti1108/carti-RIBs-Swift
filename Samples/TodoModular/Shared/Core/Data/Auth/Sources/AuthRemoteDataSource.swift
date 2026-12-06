import AuthDomain

/// 로그인 원격 저장소. 구현은 `AuthInfrastructure`에 있다. 샘플은 서버 응답 모양이 따로 없어 결과를 Domain 값으로 돌려준다.
@MainActor
public protocol AuthRemoteDataSource: AnyObject {
    /// 호출한 Task가 취소되면 요청도 취소되고 `CancellationError`를 던진다.
    func signIn(userName: String) async throws(CancellationError) -> AuthResult
}
