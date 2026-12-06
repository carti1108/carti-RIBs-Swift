import AuthDomain
import Testing
import TimeTesting

/// 테스트가 넘기는 시계를 Domain의 의존 프로토콜로 감싼다.
@MainActor
private final class ManualSessionClock: SessionClock {
    let clock = ManualClock()

    func sleep(for duration: Duration) async throws(CancellationError) {
        try await clock.sleep(for: duration)
    }
}

/// 메인 액터에 쌓인 Task가 다음 대기 지점까지 돌도록 양보한다.
@MainActor
private func settle() async {
    for _ in 0..<50 { await Task.yield() }
}

@MainActor
struct ObserveSessionTimeUseCaseTests {
    private let sessionClock = ManualSessionClock()

    @Test func 구독했을때_시간이지나면_0부터1초마다보내는지() async {
        // given
        let useCase = ObserveSessionTimeUseCaseImpl(clock: sessionClock)
        var received: [Int64] = []
        let task = Task {
            for await seconds in useCase.execute() {
                received.append(seconds)
                if seconds == 2 { return }
            }
        }
        await settle()
        #expect(received == [0])

        // when
        await sessionClock.clock.advance(by: .milliseconds(2_500))
        await task.value

        // then
        #expect(received == [0, 1, 2])
    }

    @Test func 구독하고있을때_받는Task를취소하면_세기를멈추는지() async {
        // given
        let useCase = ObserveSessionTimeUseCaseImpl(clock: sessionClock)
        var received: [Int64] = []
        let task = Task {
            for await seconds in useCase.execute() { received.append(seconds) }
        }
        await settle()
        await sessionClock.clock.advance(by: .seconds(1))

        // when
        task.cancel()
        await task.value
        await sessionClock.clock.advance(by: .seconds(5))

        // then
        #expect(received == [0, 1])
    }
}
