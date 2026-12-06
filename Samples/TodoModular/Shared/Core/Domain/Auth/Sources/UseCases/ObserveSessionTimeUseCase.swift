/// 로그인한 뒤 지난 초를 0부터 1초마다 받는다. 받는 쪽이 멈추면(Task 취소) 세는 일도 멈춘다.
@MainActor
public protocol ObserveSessionTimeUseCase {
    func execute() -> AsyncStream<Int64>
}

@MainActor
public struct ObserveSessionTimeUseCaseImpl: ObserveSessionTimeUseCase {
    public static let tick: Duration = .seconds(1)

    private let clock: any SessionClock

    public init(clock: any SessionClock) {
        self.clock = clock
    }

    public func execute() -> AsyncStream<Int64> {
        let clock = clock
        return AsyncStream { continuation in
            let counting = Task { @MainActor in
                var seconds: Int64 = 0
                while true {
                    continuation.yield(seconds)
                    do {
                        try await clock.sleep(for: Self.tick)
                    } catch {
                        break
                    }
                    seconds += 1
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in counting.cancel() }
        }
    }
}
