### ADR-0039 채널 화면은 생성된 피처 코덱으로 만들고, 셸 디스패처도 생성하며, 재진입한 액션은 큐로 순서를 지킨다
- 상태: 채택 (결정 3·6은 ADR-0041로 대체됨)
- 날짜: 2026-12-01
- 배경:
  - #41에서 LoggedOut만 앱 채널로 옮겼다. 나머지 화면은 화면별 손 브리지(Web `ChannelViewBridge`·`ViewMounts`, Android `AndroidScreenChannel`·`nativeAttachScreen` 등)로 남아 있었다.
  - 피처마다 코덱 클로저(`encodeState`·`decodeAction`)를 손으로 넘기고, TS·Kotlin 셸도 메시지 해석과 `screenId` 분배를 손으로 썼다.
  - 동기 셸(Web)에서는 Swift가 `render`를 보내는 호출 안에서 JS가 `action`을 돌려보낼 수 있다. 그대로 처리하면 인터랙터가 렌더 도중에 다시 불린다.
- 결정:
  1. `RIBsChannel`에 `ChannelFeature` 프로토콜(`name`, `encodeState`, `decodeAction`)을 두고 `Channel.makeScreen(_ feature:)`로 화면을 만든다. bridge-gen은 피처마다 `<Feature>ChannelFeature`와 등록 테이블 `bridgeChannelFeatures()`를 만든다.
  2. 생성 Swift 코덱은 `import protocol RIBsChannel.ChannelFeature`로 프로토콜 하나만 가져온다. 계약 타입 이름(`Channel` 등)과 겹치지 않게 하려는 것이다.
  3. bridge-gen은 TS·Kotlin에도 메시지 타입, 피처 뷰 인터페이스(`ChannelFeatureView`: `mount`·`render`·`unmount`), `screenId`별 디스패처(`createChannelDispatcher`, `ChannelDispatcher`)를 만든다. 앱은 피처 뷰만 구현한다.
  4. 생성 Kotlin 디스패처는 Android API를 쓰지 않는다. 액션을 Swift로 보낼 스레드는 `onMain` 인자로 받고, 앱이 메인 Looper로 넘기는 함수를 준다.
  5. 채널이 셸로 보내는 중이거나 액션을 전달하는 중에 들어온 액션은 형식만 바로 검사하고(오류는 즉시 던진다) 전달은 큐에 넣는다. 바깥 작업이 끝나면 들어온 순서대로 전달하고, 그사이 내려간 화면의 액션은 버린다.
  6. 자식 자리는 #46 전까지 Swift 슬롯이 정한다. Web은 LoggedIn의 `content` 요소에 `data-slot-of`·`data-slot`을 붙여 셸이 찾게 하고, Android는 화면 트리의 `child` 노드를 그대로 쓴다.
- 고려했던 대안:
  (1) 생성 코덱에 `extension Channel { func makeLoggedOutScreen() }`을 만들기: 호출은 짧지만 생성 파일이 `Channel`을 가져와야 해서 계약에 같은 이름의 타입이 있으면 컴파일되지 않는다(테스트용 계약의 `enum Channel`).
  (2) 피처 이름 문자열과 클로저를 담은 딕셔너리로 등록하기: 피처마다 State·Action 타입이 달라 타입을 지워야 하고, 잘못 짝지은 코덱을 컴파일러가 잡지 못한다.
  (3) 재진입한 액션을 바로 처리하기: 인터랙터가 `render` 도중 다시 불려 상태가 엇갈릴 수 있다. iOS·mac의 Swift 직접 경로와 순서가 달라진다.
  (4) 재진입을 오류로 막기: 동기 셸에서 흔한 흐름(입력 즉시 반응)이 실패한다.
  (5) 셸 디스패처를 패키지(npm·Maven)로 배포하기: 피처 타입이 앱마다 달라 결국 앱별 코드가 필요하다. ADR-0037 결정 6대로 생성해 프로젝트에 넣는다.
- 결과:
  - TodoModular Web·Android의 네 화면이 모두 앱 채널로 그려진다. 화면별 JNI 함수(`nativeAttachScreen`·`nativeDetachScreen`·`nativeDispatchAction`)와 `onScreenState` 콜백, Web `ChannelViewBridge`·`ChannelHandle`·`ReactScreen`이 없어졌다.
  - 생성 TS는 타입 선언에 더해 디스패처 함수 하나를 포함한다. 테스트용 계약의 생성 디스패처는 node(`--experimental-strip-types`)와 Kotlin JVM 테스트가 직접 돌린다.
  - `new-rib --connect` 템플릿은 아직 화면별 브리지를 만든다. 템플릿이 쓰는 Web `WebScreen`·Android `BridgedScreen`은 남겨 두고, 템플릿은 따로 채널 방식으로 바꾼다.
- 관련: ADR-0031, ADR-0037, ADR-0038
