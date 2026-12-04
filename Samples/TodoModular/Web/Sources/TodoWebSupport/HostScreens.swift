import JavaScriptKit
import RIBs
import RIBsChannel

/// 루트 화면. 자식 RIB 화면 하나를 채널의 맨 위 화면으로 둔다. 그릴 것이 없어 JS 뷰를 두지 않는다.
/// 데모 페이지에서는 부모 대신 받은 이벤트를 `#demoEvent`에 보여 준다.
@MainActor
public final class HostRootScreen: ViewControllable {
    private var current: (any ChannelPlacedScreen)?

    public init() {}

    public func showScreen(_ screen: any ViewControllable) {
        let next = screen.channelPlaced
        if let current, current !== next { current.removeFromParent() }
        current = next
        next.placeAtRoot()
    }

    public func hideScreen(_ screen: any ViewControllable) {
        guard let current, current === screen else { return }
        current.removeFromParent()
        self.current = nil
    }

    /// 데모 발판이라 채널 화면이 아니다. 앱 트리(`#app`) 밖의 문단 하나에 쓴다.
    public func showEvent(_ event: String) {
        let document = JSObject.global.document.object!
        let label = document.getElementById!("demoEvent").object ?? {
            let node = DOMBuilder.element("p", id: "demoEvent")
            _ = document.body.object!.appendChild!(node)
            return node
        }()
        label.textContent = .string(event)
    }
}

/// 루트 화면을 받는 `ViewHost`. 화면은 채널 화면 트리로 그리므로(ADR-0041) DOM에 붙일 것이 없고, 루트 화면만 들고 있는다.
@MainActor
public final class HostRootViewHost: ViewHost {
    public private(set) var root: HostRootScreen?

    public init() {}

    public func show(_ view: HostRootScreen) { root = view }

    public func hide(_ view: HostRootScreen) {
        if root === view { root = nil }
    }
}
