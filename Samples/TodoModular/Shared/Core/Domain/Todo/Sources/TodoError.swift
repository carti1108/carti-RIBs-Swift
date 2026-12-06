/// 화면이 다르게 다루는 실패 세 가지. 이유(상태 코드, 디코딩 실패)는 Infrastructure 안에 둔다.
public enum TodoError: Error, Equatable, Sendable {
    /// 부른 Task가 취소됐다.
    case cancelled
    /// 지금은 가져올 수 없다. 다시 시도할 수 있다.
    case unavailable
    /// 서버가 인증을 거절했다. 다시 시도해도 같다. 다시 로그인해야 한다.
    case unauthorized
}
