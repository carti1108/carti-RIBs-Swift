import JavaScriptKit
import RIBsChannel

/// 앱 채널의 JS 쪽 끝(ADR-0037). JS가 `send(message:)`를 구현하고 `receiveChannelMessage`로 돌려준다.
@JS protocol ChannelHostBridge {
    func send(message: String)
}

/// 호스트 → 코어 메시지. JS가 메인 스레드(유일한 스레드)에서 부른다.
@JS func receiveChannelMessage(message: String) {
    MainActor.assumeIsolated { AppChannel.receive(message) }
}

/// 앱당 채널 하나. `receiveChannelMessage`는 인스턴스 없이 불리므로 진입점에서 만든 채널을 여기 둔다.
@MainActor
enum AppChannel {
    private static var channel: Channel?

    static func start(host bridge: any ChannelHostBridge) -> Channel {
        precondition(channel == nil, "AppChannel started twice")
        let channel = Channel(host: BridgedChannelHost(bridge: bridge))
        self.channel = channel
        return channel
    }

    static func receive(_ message: String) {
        guard let channel else {
            preconditionFailure("receiveChannelMessage called before the app started")
        }
        do {
            try channel.receive(message)
        } catch {
            // 호스트의 잘못된 메시지. 앱은 계속 돌고 개발자 도구에 남긴다.
            _ = JSObject.global.console.error("RIBsChannel: \(error) — \(message)")
        }
    }

    /// bridge-gen 코덱이 낸 JSON 문자열을 채널 값으로 바꾼다. 실패는 생성기 버그다.
    static func json(_ text: String) -> JSONValue {
        do {
            return try JSONValue.parse(text)
        } catch {
            preconditionFailure("bridge-gen codec produced invalid JSON: \(text)")
        }
    }
}

@MainActor
private final class BridgedChannelHost: ChannelHost {
    private let bridge: any ChannelHostBridge

    init(bridge: any ChannelHostBridge) {
        self.bridge = bridge
    }

    func send(_ message: String) { bridge.send(message: message) }
}
