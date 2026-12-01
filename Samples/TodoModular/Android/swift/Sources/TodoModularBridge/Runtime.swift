import RIBsChannel
import TodoModularAndroid

/// 프로세스에 하나뿐인 RIB 트리. `JNI.swift`의 `nativeStart`·`nativeStartDemo`가 만들고 `nativeStop`이 내린다.
@MainActor var controller: (any RibController)?

/// Kotlin이 넣어 둔 전송 계층. 있으면 `nativeStart`가 할 일 저장소를 이것으로 만든다(ADR-0033).
@MainActor var httpTransport: AndroidHTTPTransport?

/// 앱 채널(ADR-0037). `nativeStart`·`nativeStartDemo`가 컨트롤러와 함께 만들고 `nativeStop`이 내린다.
/// Kotlin이 부르는 `nativeChannelReceive`는 인스턴스 없이 불려 여기 둔다.
@MainActor var appChannel: Channel?
