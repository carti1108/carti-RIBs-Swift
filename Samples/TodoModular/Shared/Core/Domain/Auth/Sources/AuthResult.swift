/// 로그인 결과. 실패는 사용자에게 보여 줄 메시지를 담는다.
public enum AuthResult: Equatable, Sendable {
    case success(userName: String)
    case failure(message: String)
}
