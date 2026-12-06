/// 기다릴 때 쓰는 시계(ADR-0049 기술 Infrastructure). 테스트는 시간을 직접 넘기는 가짜(`TimeTesting.ManualClock`)를 넣는다.
@MainActor
public protocol SleepClock: AnyObject {
    /// `duration`만큼 기다린다. 기다리는 Task가 취소되면 `CancellationError`를 던진다.
    func sleep(for duration: Duration) async throws(CancellationError)
}

/// `Task.sleep`으로 기다리는 실제 시계.
@MainActor
public final class TaskSleepClock: SleepClock {
    public init() {}

    public func sleep(for duration: Duration) async throws(CancellationError) {
        do {
            try await Task.sleep(for: duration)
        } catch {
            throw CancellationError()
        }
    }
}
