import RIBsChannel
import TodoChannelViews

/// 앱 채널 위의 피처 화면을 bridge-gen 코덱(`<Feature>ChannelFeature`)으로 만든다(ADR-0037). 화면은 범용 채널 화면이다(ADR-0048).
@MainActor
enum AppChannelScreens {
    static func make(_ channel: Channel) -> TodoChannelViewFactory {
        TodoChannelViewFactory(
            loggedOut: { channel.makeScreen(LoggedOutChannelFeature.self) },
            loggedIn: { channel.makeScreen(LoggedInChannelFeature.self) },
            todoList: { channel.makeScreen(TodoListChannelFeature.self) },
            todoDetail: { channel.makeScreen(TodoDetailChannelFeature.self) }
        )
    }
}
