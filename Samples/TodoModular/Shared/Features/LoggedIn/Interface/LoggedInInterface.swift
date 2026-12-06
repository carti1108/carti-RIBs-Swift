import AuthDomain
import FeatureTodoDetailInterface
import FeatureTodoListInterface
import RIBs
import TodoDomain

/// 머리말에 그릴 값. 자식 화면은 상태가 아니라 `LoggedInViewContract`의 `show(_:in:)`으로 붙인다(ADR-0025).
public struct LoggedInViewState: Equatable, Sendable {
    public var userName: String
    public var sessionSeconds: Int64

    public init(userName: String, sessionSeconds: Int64 = 0) {
        self.userName = userName
        self.sessionSeconds = sessionSeconds
    }
}

public enum LoggedInViewAction: Equatable, Sendable {
    case logoutTapped
    /// 사용자가 스와이프·브라우저 뒤로 가기 같은 플랫폼 제스처로 상세를 닫았다.
    /// 뷰는 화면을 이미 뺀 뒤에 이 액션을 보낸다(ADR-0030).
    case detailDismissedByUser
}

/// 자식 화면이 놓이는 자리(#46). case 이름이 채널 wire의 `mount.slot`이다.
public enum LoggedInSlot: String, CaseIterable, Sendable {
    case list
    case detail
}

/// 뷰 계약(ADR-0048). 머리말(사용자 이름, 세션 시간)을 그리고, Router가 목록을 `list`, 상세를 `detail` 슬롯에 둔다.
/// 상세를 스택에 쌓을지, 시트로 띄울지, 목록 옆에 둘지는 플랫폼 뷰가 정한다(ADR-0030).
/// `hide`는 이미 없는 화면이면 아무 일도 하지 않는다. 사용자가 제스처로 닫은 뒤에도 Router가 부른다.
public typealias LoggedInViewContract = SlotViewContract<LoggedInViewState, LoggedInViewAction, LoggedInSlot>

@MainActor
public protocol LoggedInViewFactory: AnyObject {
    func makeLoggedInView() -> any LoggedInViewContract
}

/// 자식 Builder와 할 일 저장소는 조립 모듈이 만들어 준다. 이 피처는 자식의 Interface와 Domain만 안다(ADR-0049).
@MainActor
public protocol LoggedInDependency: Dependency {
    var observeSessionTimeUseCase: any ObserveSessionTimeUseCase { get }
    /// LoggedIn을 만들 때마다 한 번 부른다. 목록은 로그인한 동안만 살고 로그아웃하면 버린다.
    func makeTodoRepository() -> any TodoRepository
    func makeTodoListBuilder(dependency: any TodoListDependency) -> any TodoListBuildable
    func makeTodoDetailBuilder(dependency: any TodoDetailDependency) -> any TodoDetailBuildable
}

@MainActor
public protocol LoggedInListener: AnyObject {
    func didRequestLogout()
}

/// 부모가 뒤로 가기를 맡길 때 쓴다.
@MainActor
public protocol LoggedInRouting: ViewableRouting {
    func handleBackPress() -> Bool
}

@MainActor
public protocol LoggedInBuildable: Buildable {
    func build(listener: any LoggedInListener, userName: String) -> any LoggedInRouting
}
