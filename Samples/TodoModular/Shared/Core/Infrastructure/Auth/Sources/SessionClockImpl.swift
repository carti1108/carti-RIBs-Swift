import AuthDomain
import TimeInfrastructure

/// AuthDomain의 의존 프로토콜 `SessionClock`을 기술 Infrastructure의 시계로 구현한다.
@MainActor
public final class SessionClockImpl: SessionClock {
    private let clock: any SleepClock

    public init(clock: any SleepClock = TaskSleepClock()) {
        self.clock = clock
    }

    public func sleep(for duration: Duration) async throws(CancellationError) {
        try await clock.sleep(for: duration)
    }
}
