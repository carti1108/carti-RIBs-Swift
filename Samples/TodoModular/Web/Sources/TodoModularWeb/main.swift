import JavaScriptEventLoop
import JavaScriptKit
import RIBs
import RIBsChannel

// 브라우저 쪽 진입점. 앱은 JS가 시작한다(ADR-0022). 전체 앱과 데모 모두 앱 채널 호스트 하나만 받는다(ADR-0037).
// 데모 페이지는 자기 피처와 자식 피처의 뷰만 등록한다.

@JS func startTodoApp(channelHost: any ChannelHostBridge) {
    nonisolated(unsafe) let channelHost = channelHost
    MainActor.assumeIsolated {
        let channel = AppChannel.start(host: channelHost)
        TodoWebApp.start(
            viewFactory: WebViewFactory(
                loggedOut: ChannelViewFactories.loggedOut(channel),
                loggedIn: ChannelViewFactories.loggedIn(channel),
                todoList: ChannelViewFactories.todoList(channel),
                todoDetail: ChannelViewFactories.todoDetail(channel)
            ),
            transport: AppChannel.httpTransport(channel)
        )
    }
}

@JS func startLoggedOutDemo(channelHost: any ChannelHostBridge) {
    startDemo(channelHost) { demo, channel in demo.loggedOut(ChannelViewFactories.loggedOut(channel)) }
}

@JS func startLoggedInDemo(channelHost: any ChannelHostBridge) {
    startDemo(channelHost) { demo, channel in
        demo.loggedIn(
            ChannelViewFactories.loggedIn(channel),
            todoList: ChannelViewFactories.todoList(channel),
            todoDetail: ChannelViewFactories.todoDetail(channel)
        )
    }
}

@JS func startTodoListDemo(channelHost: any ChannelHostBridge) {
    startDemo(channelHost) { demo, channel in demo.todoList(ChannelViewFactories.todoList(channel)) }
}

@JS func startTodoDetailDemo(channelHost: any ChannelHostBridge) {
    startDemo(channelHost) { demo, channel in demo.todoDetail(ChannelViewFactories.todoDetail(channel)) }
}

private func startDemo(
    _ channelHost: any ChannelHostBridge,
    build: @MainActor (FeatureDemo, Channel) -> any ViewableRouting
) {
    nonisolated(unsafe) let channelHost = channelHost
    MainActor.assumeIsolated {
        let channel = AppChannel.start(host: channelHost)
        FeatureDemo.start { build($0, channel) }
    }
}

/// 쓰기 요청 스파이크(#31). `spikes/write-request.html`이 부른다. 요청은 JS 셸의 `fetch` 처리가 API 주소로 보낸다.
@JS func runWriteRequestSpike(channelHost: any ChannelHostBridge, token: String, title: String) {
    nonisolated(unsafe) let channelHost = channelHost
    MainActor.assumeIsolated {
        let channel = AppChannel.start(host: channelHost)
        WriteRequestSpike.run(transport: AppChannel.httpTransport(channel), token: token, title: title)
    }
}

/// 쓰기 요청 스파이크(#31). 요청 하나를 공유 클라이언트 없이 보낸다(PATCH·DELETE 확인용).
@JS func runTransportSpike(channelHost: any ChannelHostBridge, token: String, method: String, path: String, body: String) {
    nonisolated(unsafe) let channelHost = channelHost
    MainActor.assumeIsolated {
        let channel = AppChannel.start(host: channelHost)
        WriteRequestSpike.send(transport: AppChannel.httpTransport(channel), token: token, method: method, path: path, body: body)
    }
}

JavaScriptEventLoop.installGlobalExecutor()
