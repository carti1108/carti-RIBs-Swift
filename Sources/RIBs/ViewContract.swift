/// 화면 상태 하나를 그리고 입력을 액션 하나로 보내는 뷰 계약(ADR-0048). 피처 계약은 이것의 typealias다.
/// 예: `typealias LoggedOutViewContract = StateViewContract<LoggedOutViewState, LoggedOutViewAction>`.
///
/// 코어는 이 모양을 강제하지 않는다. 명령형 메서드 계약을 쓰는 앱은 따르지 않아도 된다.
@MainActor
public protocol StateViewContract<State, Action>: Presentable, ViewControllable {
    associatedtype State
    associatedtype Action

    /// 뷰 → Interactor. Interactor가 `didBecomeActive`에서 설정하고 `willResignActive`에서 nil로 지운다.
    /// nil이면 입력은 버려진다.
    var onAction: (@MainActor (Action) -> Void)? { get set }

    /// 화면 상태 전체를 한 번에 넘긴다. 플랫폼이 중간 상태를 그리지 않는다.
    func render(_ state: State)
}

/// 자식 화면을 둘 자리(슬롯)가 있는 ``StateViewContract``. 슬롯은 피처 Interface가 `<Feature>Slot` enum으로 선언한다.
/// Router가 자식을 붙일 때 ``show(_:in:)``, 뗄 때 ``hide(_:)``를 부른다.
/// 슬롯에 놓인 자식을 어떻게 보일지(겹칠지, 나란히 둘지)는 플랫폼 뷰가 정한다.
@MainActor
public protocol SlotViewContract<State, Action, Slot>: StateViewContract {
    associatedtype Slot

    func show(_ child: any ViewControllable, in slot: Slot)

    /// 이미 없는 자식이면 아무 일도 하지 않는다.
    func hide(_ child: any ViewControllable)
}
