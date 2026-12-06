/// 세션 시간을 셀 때 기다리는 시계. Domain이 바깥 기능을 쓰려고 선언한 의존 프로토콜이다(ADR-0048).
/// 구현은 `AuthInfrastructure`의 `SessionClockImpl`이 `TimeInfrastructure`의 시계로 한다.
@MainActor
public protocol SessionClock: AnyObject {
    /// `duration`만큼 기다린다. 기다리는 Task가 취소되면 `CancellationError`를 던진다.
    func sleep(for duration: Duration) async throws(CancellationError)
}
