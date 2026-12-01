import FeatureLoggedOutAndroid
import FeatureLoggedOutInterface
import RIBsChannel

/// 앱 채널 위의 피처 화면을 bridge-gen 코덱으로 만든다(ADR-0037). 나머지 화면은 #44에서 옮긴다.
@MainActor
enum AppChannelScreens {
    static func loggedOut(_ channel: Channel) -> LoggedOutAndroidViewFactory.ChannelScreenMaker {
        {
            channel.makeScreen(
                feature: "LoggedOut",
                encodeState: { json(encodeLoggedOutViewStateJSON($0)) },
                decodeAction: { try decodeLoggedOutViewActionJSON($0.serialized) }
            )
        }
    }

    /// bridge-gen 코덱이 낸 JSON 문자열을 채널 값으로 바꾼다. 실패는 생성기 버그다.
    private static func json(_ text: String) -> JSONValue {
        do {
            return try JSONValue.parse(text)
        } catch {
            preconditionFailure("bridge-gen codec produced invalid JSON: \(text)")
        }
    }
}
