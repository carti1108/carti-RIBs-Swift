### ADR-0047 채널 화면의 기반 클래스와 `ChannelPlacedScreen`을 `RIBsChannel`로 옮긴다
- 상태: 채택
- 날짜: 2026-12-04
- 배경:
  - TodoModular의 두 support 모듈에 채널 화면 기반 클래스가 하나씩 있다.
    - Android `TodoAndroidSupport.ChannelBridgedScreen`, Web `TodoWebSupport.ChannelWebScreen`
    - 두 클래스는 액션을 넘기는 메서드 이름(`send`/`handle`)과 doc 주석만 다르다.
    - 함께 둔 `ChannelPlacedScreen` 프로토콜과 `ViewControllable.channelPlaced`는 두 모듈에 똑같이 복사돼 있다.
  - `new-rib`의 플랫폼 템플릿은 이 클래스를 상속하는 화면을 만든다(ADR-0045). 그래서 `--android-support`·`--web-support`로 support 모듈 이름을 받아야 하고, 이 클래스가 없는 앱에서는 생성 코드가 빌드되지 않는다.
  - ADR-0045 대안 3에서 이 통합을 따로 검토하기로 했다. 공개 API가 바뀌므로 0.3.0 전에 정한다.
  - `RIBsChannel`은 지금 의존이 없다. `ViewControllable`은 `RIBs`에 있다. 빌드 도구 `BridgeGenCore`가 JSON 파서 때문에 `RIBsChannel`에 의존한다.
- 결정:
  1. `RIBsChannel`에 둔다.
     - `open class ChannelViewControllable<State, Action>: ChannelPlacedScreen`. 지금 두 기반 클래스와 같은 멤버를 갖는다: `channelScreen`, `channelScreenId`, `setActive`, `placeAtRoot`, `place(in:slot:)`, `removeFromParent`, `render`.
     - 액션 메서드는 `open func handle(_ action: Action)`로 한다. 뷰 계약의 `handle(_ action:)` 모양(README "새 RIB 만들기")과 맞춘다.
     - `ChannelPlacedScreen` 프로토콜과 `ViewControllable.channelPlaced`.
  2. `RIBsChannel`이 `RIBs`에 의존한다. 둘 다 표준 라이브러리만 쓰므로 `RIBsChannel`의 Foundation 없음 규칙은 그대로다.
  3. 샘플 정리
     - support 모듈의 `ChannelBridgedScreen`·`ChannelWebScreen`·`ChannelPlacedScreen`을 지운다.
     - 피처 화면은 `ChannelViewControllable`을 상속한다. Android 피처의 `send` 오버라이드는 `handle`로 바꾼다.
  4. `new-rib`
     - 템플릿은 `RIBsChannel`만 import하고 `ChannelViewControllable`을 상속한다. 두 플랫폼 템플릿은 접미사(`Android`/`Web`)만 다르다.
     - `--android-support`·`--web-support`를 없앤다. 주면 없어진 옵션이라는 오류로 실패한다. ADR-0045 결정 2의 옵션 목록을 대체한다.
     - Web 템플릿도 플러그인 테스트에서 호스트 컴파일로 확인한다.
- 고려했던 대안:
  1. **새 제품 `RIBsChannelScreen`(RIBs + RIBsChannel 의존)에 두기**: `RIBsChannel`과 `BridgeGenCore`가 `RIBs`를 모른 채로 남는다. 대신 클래스 하나와 프로토콜 하나를 위해 제품, 타깃, API 덤프가 하나씩 늘고, 앱은 모듈을 둘 import한다.
  2. **`ViewControllable` 없이 `RIBsChannel`에 두고, 샘플이 준수만 더하기**: 의존은 늘지 않는다. 대신 `channelPlaced` 변환과 `ViewContract` 준수를 앱마다 다시 써야 하고, 템플릿이 여전히 앱 쪽 코드에 기댄다.
  3. **합치지 않기**: 공개 API가 늘지 않는다. 대신 support 모듈의 복사본 두 벌과 `--*-support` 옵션이 남고, 템플릿은 TodoModular 구조에서만 빌드된다.
- 결과:
  - `new-rib`이 만든 플랫폼 화면이 support 모듈 없이 `RIBs`·`RIBsChannel`만으로 빌드된다.
  - `RIBsChannel` 공개 API에 `ChannelViewControllable`과 `ChannelPlacedScreen`이 더해지고, API 덤프가 바뀐다.
  - `BridgeGenCore`도 빌드할 때 `RIBs`를 함께 컴파일한다. 코드에서 쓰지는 않는다.
  - `new-rib` 옵션이 또 바뀐다. 0.3.0 변경 기록의 `new-rib` 항목에 함께 적는다.
- 관련: ADR-0004, ADR-0019, ADR-0037, ADR-0041, ADR-0045
