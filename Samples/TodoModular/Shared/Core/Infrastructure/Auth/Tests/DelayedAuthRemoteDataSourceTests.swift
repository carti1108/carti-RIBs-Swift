import AuthDomain
import AuthInfrastructure
import Testing
import TimeTesting

/// 메인 액터에 쌓인 Task가 다음 대기 지점까지 돌도록 양보한다.
@MainActor
private func settle() async {
    for _ in 0..<50 { await Task.yield() }
}

@MainActor
struct DelayedAuthRemoteDataSourceTests {
    @Test func 지연을정했을때_로그인하면_지연뒤에실패이름만실패하는지() async throws {
        // given
        let clock = ManualClock()
        let dataSource = DelayedAuthRemoteDataSource(delay: .milliseconds(800), clock: clock)
        var results: [AuthResult] = []
        let task = Task {
            results.append(try await dataSource.signIn(userName: "carti"))
            results.append(try await dataSource.signIn(userName: DelayedAuthRemoteDataSource.failingName))
        }
        await settle()
        #expect(results.isEmpty)

        // when
        await clock.advance(by: .milliseconds(1_600))
        try await task.value

        // then
        #expect(results == [.success(userName: "carti"), .failure(message: DelayedAuthRemoteDataSource.failureMessage)])
    }
}

@MainActor
struct SessionClockImplTests {
    @Test func 기술시계를넣었을때_기다리면_그시계로기다리는지() async {
        // given
        let clock = ManualClock()
        let sessionClock = SessionClockImpl(clock: clock)
        var woke = false
        let task = Task {
            try? await sessionClock.sleep(for: .seconds(1))
            woke = true
        }
        await settle()
        await clock.advance(by: .milliseconds(500))
        #expect(!woke)

        // when
        await clock.advance(by: .milliseconds(500))
        await task.value

        // then
        #expect(woke)
    }
}
