import TimeInfrastructure

/// 시간을 테스트가 넘기는 시계. 실제로 자지 않는다.
@MainActor
public final class ManualClock: SleepClock {
    private struct Sleeper {
        let deadline: Duration
        let continuation: CheckedContinuation<Void, Never>
    }

    public private(set) var now: Duration = .zero
    private var sleepers: [UInt64: Sleeper] = [:]
    private var nextID: UInt64 = 0

    public init() {}

    public func sleep(for duration: Duration) async throws(CancellationError) {
        let id = nextID
        nextID += 1
        let deadline = now + duration
        await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                if Task.isCancelled {
                    continuation.resume()
                } else {
                    sleepers[id] = Sleeper(deadline: deadline, continuation: continuation)
                }
            }
        } onCancel: {
            Task { @MainActor in self.wake(id) }
        }
        if Task.isCancelled { throw CancellationError() }
    }

    /// `duration`만큼 시간을 넘기며 마감이 지난 대기를 순서대로 깨운다. 깨운 Task가 다음 대기까지 돌도록 양보한다.
    public func advance(by duration: Duration) async {
        let target = now + duration
        while let (id, sleeper) = sleepers.filter({ $0.value.deadline <= target })
            .min(by: { $0.value.deadline < $1.value.deadline })
        {
            now = sleeper.deadline
            wake(id)
            for _ in 0..<Self.yieldsPerWake { await Task.yield() }
        }
        now = target
    }

    /// 깨운 Task가 다음 대기 지점까지 도는 데 충분한 양보 횟수(`runCurrent`와 같은 값).
    private static let yieldsPerWake = 50

    private func wake(_ id: UInt64) {
        sleepers.removeValue(forKey: id)?.continuation.resume()
    }
}
