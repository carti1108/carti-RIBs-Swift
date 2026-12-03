### ADR-0037 Web·Android 호스트와 코어는 앱당 채널 하나로 JSON 메시지를 주고받는다
- 상태: 채택 (임시 배치는 ADR-0041로 대체됨)
- 날짜: 2026-12-01
- 배경:
  - 지금 Web·Android 샘플은 화면마다 브리지를 따로 둔다. Web은 BridgeJS로 화면별 `@JS` 뷰 클래스(ADR-0022), Android는 화면별 swift-java 채널과 `AndroidScreenChannel`의 화면 switch를 쓴다. 화면이 늘면 FFI 표면과 손 연결 코드가 화면 수만큼 는다.
  - bridge-gen(0.2.1)은 이미 화면별 상태·액션의 JSON 코덱과 TS·Kotlin 타입을 만든다. FFI 표면만 줄이면 호스트는 문자열 두 함수만 구현하면 된다.
  - 자식 화면 배치는 `RIBsWeb.WebScreenSlot`·`RIBsAndroid.AndroidScreenSlot`이 코어 쪽에서 DOM·Android 뷰를 다뤄 왔다(ADR-0023, ADR-0030).
- 결정:
  1. 채널은 앱당 하나다. 모든 메시지는 `screenId`(또는 포트 메시지는 `requestId`)로 대상을 가린다.
  2. 코어는 화면 id 트리(`mount`의 `parentId`·`slot`)만 보내고, 화면을 어디에 어떻게 놓을지는 호스트가 정한다. 코어는 DOM·Android 뷰를 모른다.
  3. 상태는 `render`마다 전체 스냅숏을 보낸다. diff는 실측 후 필요할 때 따로 정한다.
  4. `Date`는 epoch 밀리초 숫자로 보낸다.
  5. raw 값을 명시한 enum은 raw 값 그대로, 연관값 enum은 `{"kind": …, …}` 객체로 보낸다.
  6. 호스트 쪽 TS·Kotlin 런타임은 bridge-gen이 생성해 앱 프로젝트에 넣는다. npm·Maven 패키지로 배포하지 않는다.
  7. 포트 오류는 결과 타입 안의 case로 넘긴다. 플랫폼이 만드는 오류는 설명 문자열을 담은 전송 오류 하나뿐이다.
  8. 채널 코드는 새 타깃 `RIBsChannel`(다른 타깃에 의존하지 않고, `Sources/RIBs`처럼 표준 라이브러리와 `_Concurrency`만 씀)에 둔다. FFI 두 함수(BridgeJS `@JS`, swift-java export)는 앱(샘플) 쪽에 둔다. `RIBsWeb`·`RIBsAndroid`는 JavaScriptKit·swift-java에 의존하지 않으므로 라이브러리에 두면 새 의존성이 생긴다.
  9. 메시지 형식은 `docs/wire-format.md`가 원본이다. 모든 메시지에 `"v": 1`을 넣는다.
  - iOS·mac은 채널을 쓰지 않고 Swift 타입을 직접 쓴다.
- 고려했던 대안:
  (1) 화면별 손 바인딩 유지: 지금 방식이다. 화면이 늘 때마다 FFI 함수와 switch가 늘고, Web·Android가 같은 일을 두 번 한다.
  (2) 화면별 바인딩 생성(UniFFI, Skip Fuse 방식): 손 코드는 줄지만 FFI 표면은 화면 수만큼 남는다. UniFFI는 Wasm을 지원하지 않고, 생성기를 플랫폼마다 둬야 한다.
  (3) 바이너리 채널(Protobuf·FlatBuffers 등): 크기·속도는 낫지만 스키마 도구가 하나 더 붙고 Web·Android 디버깅에서 메시지를 바로 읽을 수 없다. 큰 상태의 비용을 실측한 뒤 다시 본다.
  (4) 코어를 Kotlin·JS로 변환(Skip Lite 방식): 공유 Swift 코드를 그대로 실행하지 않아 RIBs 생명주기·동시성 의미가 플랫폼마다 달라질 수 있다.
  (5) UI까지 공유(Swift로 DOM·Compose 그리기): ADR-0022·ADR-0026에서 뷰는 플랫폼이 그리기로 했다. 바꿀 이유가 없다.
  (6) 화면마다 채널 하나: 메시지 순서가 화면 사이에 보장되지 않고, mount/unmount를 따로 맞춰야 한다. 앱당 하나면 순서가 채널 순서로 정해진다.
- 결과:
  - 1단계(#41)는 TodoModular LoggedOut만 채널로 옮긴다. 다른 화면은 기존 화면별 브리지를 쓰고 #44에서 옮긴다. 그동안 두 방식이 함께 있다.
  - FFI 두 함수: Web은 BridgeJS `@JS protocol ChannelHostBridge { send(message:) }`와 `@JS func receiveChannelMessage(message:)`. Android는 기존 손 JNI 표면(ADR-0010)에 맞춰 `@_cdecl nativeChannelReceive`와 Kotlin 콜백 `SwiftBridge.onChannelMessage(byte[])`로 둔다. 문자열 두 개만 오가므로 swift-java 핸들(arena 수명 관리)이 필요 없다.
  - `ChannelScreen`은 만들 때가 아니라 `mount()`를 부를 때 `mount`를 보낸다. 플랫폼 화면은 인터랙터가 `listener`를 붙일 때(`didBecomeActive`) mount하고, 뗄 때(`willResignActive`) unmount한다. 공유 코드와 iOS는 바뀌지 않는다. 다시 활성화되면 같은 id로 다시 mount한다.
  - 배치(#46 전까지 임시): 자리는 여전히 Swift 슬롯·화면 트리가 정한다.
    - Web: Swift가 화면 요소를 만들고 `data-screen-id`를 붙인다. 문서 밖이면 숨긴 `#ribsChannelParking`에 넣는다. 호스트는 `mount`를 받으면 이 id로 요소를 찾아 그 안에 그린다. 슬롯이 요소를 붙이면 보관 영역에서 옮겨진다.
    - Android: 화면 트리 노드에 `channelScreenId`를 넣는다. Compose는 이 id로 채널 상태를 찾는다.
  - 호스트가 보낸 메시지가 잘못되면 Web은 개발자 도구에 오류를 남기고 계속 돈다. Android는 보내는 쪽이 앱의 Kotlin뿐이라 계약 위반으로 멈춘다.
  - 자식 슬롯(`parentId`·`slot`)은 envelope에만 있고, 코어 레지스트리는 #46에서 채운다. 그 전까지 `WebScreenSlot`·`AndroidScreenSlot`은 그대로 쓴다.
  - `request`·`response`는 envelope 형식만 정하고, 포트 프록시는 #45에서 만든다.
  - `Int64`·`UInt64`·`Decimal` 문자열 전송, 비문자열 키 딕셔너리는 #43에서 wire 규칙으로 더한다.
- 관련: ADR-0003, ADR-0004, ADR-0022, ADR-0023, ADR-0026, ADR-0033
