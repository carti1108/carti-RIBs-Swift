import RIBsChannel
import TodoChannelViews

/// 피처 화면을 앱 채널(ADR-0037)과 잇는다. 코덱은 `Generated/BridgeCodec.swift`의 `<Feature>ChannelFeature`다.
/// 피처 화면은 Android와 같은 범용 채널 화면이다(ADR-0048).
@MainActor
enum ChannelViewFactories {
    static func make(_ channel: Channel) -> TodoChannelViewFactory {
        TodoChannelViewFactory(
            loggedOut: { channel.makeScreen(LoggedOutChannelFeature.self) },
            loggedIn: { channel.makeScreen(LoggedInChannelFeature.self) },
            todoList: { channel.makeScreen(TodoListChannelFeature.self) },
            todoDetail: { channel.makeScreen(TodoDetailChannelFeature.self) }
        )
    }
}
