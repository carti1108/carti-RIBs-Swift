import RIBs
import RIBsAndroid
import RIBsChannel

/// 조립 쪽 화면 종류. 화면 트리(JSON)의 `kind`다.
public enum HostScreenKind {
    public static let root = "root"
}

/// 루트 화면. 자식 RIB 화면 하나를 채널의 맨 위 화면으로 둔다(ADR-0041).
/// 화면 트리(JSON)에는 단독 실행 앱이 부모 대신 받은 이벤트(`event`)만 싣는다.
@MainActor
public final class HostRootScreen: AndroidScreen {
    private var current: (any ChannelPlacedScreen)?
    private var event: String?

    public init(renderer: AndroidRenderer) {
        super.init(kind: HostScreenKind.root, renderer: renderer)
    }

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

    /// 단독 실행 앱이 부모 대신 받은 이벤트를 보여 줄 때 쓴다.
    public func showEvent(_ event: String) {
        self.event = event
        setNeedsRender()
    }

    override public func state() -> [String: RibValue] {
        guard let event else { return [:] }
        return ["event": .string(event)]
    }
}
