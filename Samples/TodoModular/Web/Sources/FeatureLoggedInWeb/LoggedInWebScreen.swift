import FeatureLoggedInInterface
import JavaScriptKit
import RIBs
import RIBsChannel
import TodoWebSupport

/// 로그인 피처의 웹 화면을 만든다. 자식 화면은 `LoggedInSlot` 자리에만 두어 자식 피처를 모른다.
/// 상태와 액션은 앱 채널로 오간다(ADR-0037). 채널 화면의 코덱은 조립 쪽이 `makeChannelScreen`으로 준다.
@MainActor
public final class LoggedInWebViewFactory: LoggedInViewFactory {
    public typealias ChannelScreenMaker = @MainActor () -> ChannelScreen<LoggedInViewState, LoggedInViewAction>

    private let makeChannelScreen: ChannelScreenMaker

    public init(makeChannelScreen: @escaping ChannelScreenMaker) {
        self.makeChannelScreen = makeChannelScreen
    }

    public func makeLoggedInView() -> any LoggedInViewContract {
        LoggedInWebScreen(channelScreen: makeChannelScreen())
    }
}

/// 목록은 `list`, 상세는 `detail` 슬롯에 둔다(ADR-0041). 상세가 목록을 가리는 것은 JS 셸 뷰가 정한다.
/// 상세는 브라우저 기록 항목 하나를 차지한다. 브라우저가 그 항목을 벗어나면 상세를 먼저 떼고 공유 코드에 알린다(ADR-0030).
///
/// 기록은 이 화면보다 오래 남는다(새로고침, 로그아웃 뒤 재로그인, 앞으로 가기). 그래서 "지금 상세의 항목인가"는
/// `history.state`가 이 상세에 준 토큰과 같은지로만 판단한다. `history.back()`은 부르지 않는다. 비동기라 그 사이 열린 상세와 엇갈린다.
@MainActor
public final class LoggedInWebScreen: ChannelWebScreen<LoggedInViewState, LoggedInViewAction>, LoggedInViewContract {
    private static let tokenPrefix = "ribsDetail:"

    public weak var listener: (any LoggedInPresentableListener)? {
        didSet { setActive(listener != nil) }
    }
    private var list: (any ChannelPlacedScreen)?
    private var detail: (any ChannelPlacedScreen)?
    /// 지금 열린 상세가 차지한 기록 항목의 `history.state`.
    private var detailToken: String?
    private var onPopState: JSClosure?

    override init(channelScreen: ChannelScreen<LoggedInViewState, LoggedInViewAction>) {
        super.init(channelScreen: channelScreen)
        let onPopState = JSClosure { [weak self] _ in
            MainActor.assumeIsolated { self?.browserDidGoBack() }
            return .undefined
        }
        _ = JSObject.global.addEventListener!("popstate", onPopState)
        self.onPopState = onPopState
    }

    isolated deinit {
        if let onPopState {
            _ = JSObject.global.removeEventListener!("popstate", onPopState)
        }
    }

    override public func handle(_ action: LoggedInViewAction) { listener?.handle(action) }

    public func showList(_ screen: any ViewControllable) {
        list = place(screen, replacing: list, in: .list)
    }

    public func showDetail(_ screen: any ViewControllable) {
        detail = place(screen, replacing: detail, in: .detail)
        let token = Self.tokenPrefix + String(UInt64.random(in: .min ... .max))
        detailToken = token
        // 닫힌 상세가 남긴 항목 위에 있으면 그 항목을 다시 쓴다. 아니면 항목을 더한다.
        if Self.isOnLeftoverEntry {
            _ = Self.history.replaceState!(token, "")
        } else {
            _ = Self.history.pushState!(token, "")
        }
    }

    public func hideDetail(_ screen: any ViewControllable) {
        guard let detail, detail === screen else { return }
        // Router가 닫았다. 기록 항목은 그대로 두고, 다음 상세가 다시 쓴다.
        removeDetail()
    }

    private func place(
        _ screen: any ViewControllable,
        replacing previous: (any ChannelPlacedScreen)?,
        in slot: LoggedInSlot
    ) -> any ChannelPlacedScreen {
        let next = screen.channelPlaced
        if let previous, previous !== next { previous.removeFromParent() }
        next.place(in: channelScreenId, slot: slot.rawValue)
        return next
    }

    private func browserDidGoBack() {
        guard detail != nil, Self.history.state.string != detailToken else { return }
        removeDetail()
        listener?.handle(.detailDismissedByUser)
    }

    private func removeDetail() {
        detail?.removeFromParent()
        detail = nil
        detailToken = nil
    }

    private static var history: JSObject { JSObject.global.history.object! }
    private static var isOnLeftoverEntry: Bool { history.state.string?.hasPrefix(tokenPrefix) ?? false }
}
