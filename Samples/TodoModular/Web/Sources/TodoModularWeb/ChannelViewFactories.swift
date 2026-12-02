import FeatureLoggedInWeb
import FeatureLoggedOutWeb
import FeatureTodoDetailWeb
import FeatureTodoListWeb
import RIBsChannel

/// 피처의 웹 화면을 앱 채널(ADR-0037)과 잇는다. 코덱은 `Generated/BridgeCodec.swift`의 `<Feature>ChannelFeature`다.
@MainActor
enum ChannelViewFactories {
    static func loggedOut(_ channel: Channel) -> LoggedOutWebViewFactory {
        LoggedOutWebViewFactory { channel.makeScreen(LoggedOutChannelFeature.self) }
    }

    static func loggedIn(_ channel: Channel) -> LoggedInWebViewFactory {
        LoggedInWebViewFactory { channel.makeScreen(LoggedInChannelFeature.self) }
    }

    static func todoList(_ channel: Channel) -> TodoListWebViewFactory {
        TodoListWebViewFactory { channel.makeScreen(TodoListChannelFeature.self) }
    }

    static func todoDetail(_ channel: Channel) -> TodoDetailWebViewFactory {
        TodoDetailWebViewFactory { channel.makeScreen(TodoDetailChannelFeature.self) }
    }
}
