/// 메인 액터에 쌓인 Task가 다음 대기 지점까지 돌도록 양보한다(코루틴 테스트의 `runCurrent`).
@MainActor
public func runCurrent() async {
    for _ in 0..<50 { await Task.yield() }
}
