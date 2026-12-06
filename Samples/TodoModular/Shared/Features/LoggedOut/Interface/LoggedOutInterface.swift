import AuthDomain
import RIBs

/// 화면에 그릴 값 전체. 플랫폼은 이 값만 보고 그린다(ADR-0025).
public struct LoggedOutViewState: Equatable, Sendable {
    public var errorMessage: String?
    public var isLoading: Bool

    public init(errorMessage: String? = nil, isLoading: Bool = false) {
        self.errorMessage = errorMessage
        self.isLoading = isLoading
    }
}

/// 뷰 → 공유 코드: 사용자 입력.
public enum LoggedOutViewAction: Equatable, Sendable {
    case loginTapped(rawName: String)
}

/// 뷰 계약(ADR-0048). 플랫폼이 구현한다.
public typealias LoggedOutViewContract = StateViewContract<LoggedOutViewState, LoggedOutViewAction>

/// 플랫폼이 이 피처의 뷰를 만들어 준다.
@MainActor
public protocol LoggedOutViewFactory: AnyObject {
    func makeLoggedOutView() -> any LoggedOutViewContract
}

@MainActor
public protocol LoggedOutDependency: Dependency {
    var signInUseCase: any SignInUseCase { get }
}

/// 자식 → 부모: 로그인 성공. 라우팅은 부모가 정한다.
@MainActor
public protocol LoggedOutListener: AnyObject {
    func didLogin(userName: String)
}

@MainActor
public protocol LoggedOutBuildable: Buildable {
    func build(listener: any LoggedOutListener) -> any ViewableRouting
}
