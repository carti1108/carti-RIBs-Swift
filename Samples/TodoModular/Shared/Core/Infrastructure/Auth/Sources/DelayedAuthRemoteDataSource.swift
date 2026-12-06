import AuthData
import AuthDomain
import TimeInfrastructure

/// 네트워크 대신 지연만 주는 샘플 원격 저장소. 이름이 `failingName`이면 실패한다.
@MainActor
public final class DelayedAuthRemoteDataSource: AuthRemoteDataSource {
    public static let failingName = "fail"
    public static let failureMessage = "로그인에 실패했습니다"

    private let delay: Duration
    private let clock: any SleepClock

    public init(delay: Duration, clock: any SleepClock = TaskSleepClock()) {
        precondition(delay >= .zero, "delay must not be negative: \(delay)")
        self.delay = delay
        self.clock = clock
    }

    public func signIn(userName: String) async throws(CancellationError) -> AuthResult {
        try await clock.sleep(for: delay)
        return userName == Self.failingName
            ? .failure(message: Self.failureMessage)
            : .success(userName: userName)
    }
}
