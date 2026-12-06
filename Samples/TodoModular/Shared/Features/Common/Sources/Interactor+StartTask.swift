import RIBs

// 화면 피처들이 함께 쓰는 표현 계층 도구(ADR-0048 PresentationCommon).
// 피처 모듈만 쓰므로 `package` 접근 수준으로 둔다. 패키지 밖(플랫폼 앱)에는 보이지 않는다.
extension Interactor {
    /// 활성 구간에 묶인 Task를 띄운다. 활성 구간 밖에서 부르는 것은 샘플 코드의 버그라 실패시킨다.
    @discardableResult
    package func startTask(_ operation: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        do {
            return try task(operation)
        } catch {
            preconditionFailure("\(type(of: self)) started a task outside its active scope: \(error)")
        }
    }
}
