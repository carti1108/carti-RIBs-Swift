import JavaScriptKit
import RIBs
import RIBsChannel

/// 앱 채널(ADR-0037)로 그리는 웹 화면의 기반. 피처별 웹 화면이 상속한다.
///
/// 자리(`element`)는 Swift가 만들고 슬롯이 배치한다(#46 전까지). JS 호스트는 `mount` 때 `data-screen-id`로 자리를 찾아 그린다.
/// 피처 화면은 인터랙터가 `listener`를 붙일 때(didBecomeActive) `setActive(true)`, 뗄 때(willResignActive) `setActive(false)`를 부른다.
@MainActor
open class ChannelWebScreen<State, Action>: DOMScreen {
    public let element: JSObject
    public let channelScreen: ChannelScreen<State, Action>

    public init(tag: String, id: String, channelScreen: ChannelScreen<State, Action>) {
        element = DOMBuilder.element(tag, id: id)
        self.channelScreen = channelScreen
        channelScreen.onAction = { [weak self] action in
            self?.handle(action)
        }
    }

    /// 호스트에서 온 액션. 피처 화면이 listener로 넘긴다.
    open func handle(_ action: Action) {}

    public final func setActive(_ isActive: Bool) {
        if isActive {
            DOMBuilder.prepareChannelHost(element, screenId: channelScreen.id)
            channelScreen.mount()
        } else {
            channelScreen.unmount()
        }
    }

    public final func render(_ state: State) {
        channelScreen.render(state)
    }
}
