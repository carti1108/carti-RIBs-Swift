import AuthDomain

/// 세션 초를 테스트가 직접 보내는 UseCase. 받는 쪽이 멈췄는지(`activeStreams`)도 알 수 있다.
@MainActor
public final class FakeObserveSessionTimeUseCase: ObserveSessionTimeUseCase {
    private var continuations: [UInt64: AsyncStream<Int64>.Continuation] = [:]
    private var nextID: UInt64 = 0

    public init() {}

    /// 아직 받고 있는 스트림 수.
    public var activeStreams: Int { continuations.count }

    public func execute() -> AsyncStream<Int64> {
        AsyncStream { continuation in
            let id = nextID
            nextID += 1
            continuations[id] = continuation
            continuation.onTermination = { [weak self] _ in
                Task { @MainActor in self?.continuations[id] = nil }
            }
        }
    }

    /// 받고 있는 모든 스트림에 지난 초를 보낸다.
    public func send(seconds: Int64) {
        continuations.values.forEach { $0.yield(seconds) }
    }
}
