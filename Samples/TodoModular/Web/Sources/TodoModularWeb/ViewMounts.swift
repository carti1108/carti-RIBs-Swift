import FeatureLoggedInWeb
import FeatureLoggedOutWeb
import FeatureTodoDetailWeb
import FeatureTodoListWeb
import RIBsChannel
import TodoWebSupport

/// 피처의 웹 화면을 앱 채널(LoggedOut, ADR-0037) 또는 화면별 뷰(`ChannelViewBridge`, 나머지 화면은 #44에서 옮긴다)와 잇는다.
/// 상태 직렬화와 액션 역직렬화는 `Generated/BridgeCodec.swift`가 맡는다.
@MainActor
enum ViewMounts {
    static func loggedOut(_ channel: Channel) -> LoggedOutWebViewFactory {
        LoggedOutWebViewFactory {
            channel.makeScreen(
                feature: "LoggedOut",
                encodeState: { AppChannel.json(encodeLoggedOutViewStateJSON($0)) },
                decodeAction: { try decodeLoggedOutViewActionJSON($0.serialized) }
            )
        }
    }

    static func loggedIn(_ view: any ChannelViewBridge) -> LoggedInWebViewFactory {
        LoggedInWebViewFactory { screen in
            let handle = ChannelHandle { [weak screen] json in
                guard let action = try? decodeLoggedInViewActionJSON(json) else { return }
                screen?.send(action)
            }
            view.mount(host: screen.element, handle: handle)
            view.setContent(content: screen.content)
            screen.attach { view.render(stateJSON: encodeLoggedInViewStateJSON($0)) }
        }
    }

    static func todoList(_ view: any ChannelViewBridge) -> TodoListWebViewFactory {
        TodoListWebViewFactory { screen in
            let handle = ChannelHandle { [weak screen] json in
                guard let action = try? decodeTodoListViewActionJSON(json) else { return }
                screen?.send(action)
            }
            view.mount(host: screen.element, handle: handle)
            screen.attach { view.render(stateJSON: encodeTodoListViewStateJSON($0)) }
        }
    }

    static func todoDetail(_ view: any ChannelViewBridge) -> TodoDetailWebViewFactory {
        TodoDetailWebViewFactory { screen in
            let handle = ChannelHandle { [weak screen] json in
                guard let action = try? decodeTodoDetailViewActionJSON(json) else { return }
                screen?.send(action)
            }
            view.mount(host: screen.element, handle: handle)
            screen.attach { view.render(stateJSON: encodeTodoDetailViewStateJSON($0)) }
        }
    }
}
