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
                encodeState: encodeLoggedOutViewState,
                decodeAction: decodeLoggedOutViewAction
            )
        }
    }
}
