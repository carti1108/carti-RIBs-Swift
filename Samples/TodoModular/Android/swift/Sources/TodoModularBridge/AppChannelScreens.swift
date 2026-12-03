import RIBsChannel
import TodoModularAndroid

/// 앱 채널 위의 피처 화면을 bridge-gen 코덱(`<Feature>ChannelFeature`)으로 만든다(ADR-0037).
@MainActor
enum AppChannelScreens {
    static func make(_ channel: Channel) -> AndroidChannelScreens {
        AndroidChannelScreens(
            loggedOut: { channel.makeScreen(LoggedOutChannelFeature.self) },
            loggedIn: { channel.makeScreen(LoggedInChannelFeature.self) },
            todoList: { channel.makeScreen(TodoListChannelFeature.self) },
            todoDetail: { channel.makeScreen(TodoDetailChannelFeature.self) }
        )
    }
}
