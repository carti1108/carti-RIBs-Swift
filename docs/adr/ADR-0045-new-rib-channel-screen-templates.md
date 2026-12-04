### ADR-0045 `new-rib`의 플랫폼 템플릿은 채널 화면과 뷰 팩토리만 만든다
- 상태: 채택 (결정 1의 기반 클래스와 결정 2의 support 옵션은 ADR-0047로 대체됨)
- 날짜: 2026-12-03
- 배경:
  - ADR-0031의 `--android`·`--web` 템플릿은 화면마다 따로 두는 브리지를 만든다.
    - Android: `BridgedScreen` 기반 화면과 swift-java 핸들(`<Name>Handle.swift`)
    - Web: `WebScreen` 기반 화면과 BridgeJS 브리지(`<Name>Bridge.swift`)
  - TodoModular는 앱 채널로 옮겨 이 구조를 쓰지 않는다(ADR-0037, ADR-0039, ADR-0041). Android에서는 swift-java도 뺐다.
  - 지금 피처의 플랫폼 화면은 두 부분이다.
    - 화면: `ChannelBridgedScreen`(Android)·`ChannelWebScreen`(Web)을 상속하고 `listener`와 액션 전달만 둔다.
    - 뷰 팩토리: `ChannelScreenMaker`를 받아 화면을 만든다.
  - 슬롯이 없는 화면(LoggedOut, TodoList, TodoDetail)은 두 플랫폼에서 기반 클래스 이름만 다르다.
  - 템플릿이 만든 코드는 지금 샘플 구조로는 빌드되지 않는다.
  - 템플릿만 쓰는 support 클래스(`BridgedScreen`·`ScreenContext`·`ScreenRegistry`, Web `WebScreen`)가 남아 있다.
- 결정:
  1. **만드는 파일**: 플랫폼마다 `<소스>/<Prefix><Name><Platform>/<Name><Platform>Screen.swift` 하나만 만든다.
     - 뷰 팩토리 `<Name><Platform>ViewFactory`를 둔다. `ChannelScreenMaker`를 받는다.
     - 화면 `<Name><Platform>Screen`을 둔다. Android는 `ChannelBridgedScreen`, Web은 `ChannelWebScreen`을 상속한다. `listener`의 `didSet`에서 `setActive(listener != nil)`을 부르고, 액션은 `listener?.handle(_:)`로 넘긴다.
     - 핸들·브리지 파일은 만들지 않는다.
  2. **옵션**: `--android <소스> --android-support <모듈>`과 `--web <소스> --web-support <모듈>`만 둔다.
     - `--android-bridge`·`--web-bridge`는 없앤다. 주면 없어진 옵션이라는 오류로 실패한다.
     - 같은 브리지 타깃을 검사하던 규칙도 없앤다.
  3. **조립 쪽 연결은 출력만 한다**: 다음 단계를 안내 문구로 출력하고, 파일은 고치지 않는다.
     - Android: `AndroidChannelScreens`에 필드를, `AppChannelScreens`에 `channel.makeScreen(<Name>ChannelFeature.self)` 줄을 넣는다.
     - Web: `ChannelViewFactories`에 함수를 넣는다.
     - bridge-gen을 다시 실행한다.
     - Compose 화면과 JS 뷰를 쓴다.
  4. **슬롯 있는 화면**: 템플릿은 슬롯 없는 화면 모양이다. 자식을 두는 화면은 만든 뒤 `show…`/`hide…`를 손으로 더한다.
  5. **템플릿 전용 클래스 정리**: 템플릿만 쓰던 support 클래스를 지운다.
     - Android: `BridgedScreen`, `ScreenContext`, `ScreenRegistry`
     - Web: `WebScreen`. `DOMScreen`은 다른 사용처가 없으면 함께 지운다.
- 고려했던 대안:
  1. **플랫폼 옵션 없애기**: 화면 하나가 25줄 안팎이라 기존 피처를 베끼면 된다. 대신 놓치기 쉬운 규칙이 있다.
     - `listener`의 `didSet`에서 `setActive`를 빠뜨리면 화면이 활성이 되지 않아 액션이 버려진다.
     - 기반 클래스마다 오버라이드할 메서드 이름이 다르다(`send`/`handle`).
     - 템플릿이 이 규칙들을 지킨 코드를 만들어 준다.
  2. **bridge-gen이 슬롯 없는 화면을 생성하기**: 손으로 쓰는 파일이 사라진다. 대신 비용이 있다.
     - 생성기가 RIBs 계약의 모양(`listener`, `<F>PresentableListener.handle`)을 알아야 한다. 코어는 이 모양을 강제하지 않는다(ADR-0019).
     - 샘플 support 모듈의 기반 클래스도 알아야 한다.
     - 플랫폼 코드가 들어가는 화면(Web LoggedIn의 브라우저 기록)은 결국 손으로 쓴다.
  3. **Android·Web 기반 클래스를 `RIBsChannel`로 합치기**: `ChannelBridgedScreen`과 `ChannelWebScreen`은 액션 메서드 이름만 다르다. 합치면 템플릿이 샘플 support 모듈에 기대지 않는다. 대신 공개 API와 API 덤프가 늘고, 템플릿 정리라는 이번 범위를 넘는다. 따로 검토한다.
- 결과:
  - `new-rib`이 만든 플랫폼 화면이 지금 TodoModular 구조에서 그대로 빌드된다.
    - Android 템플릿은 플러그인 테스트에서 호스트 컴파일로 확인한다.
    - Web 템플릿은 JavaScriptKit 없이도 컴파일된다. `ChannelWebScreen`이 JavaScriptKit을 쓰지 않는다면, Web도 호스트 컴파일 확인으로 바꾼다.
  - 상태 필드나 액션 case를 더해도 Swift 연결 코드를 고칠 일이 없다. 코덱은 bridge-gen이 만든다(ADR-0031 결과의 "손으로 맞춘다"가 없어진다).
  - 조립 쪽 등록과 셸 뷰는 여전히 손으로 쓴다.
  - `new-rib` 옵션이 바뀐다. 0.3.0 변경 기록에 적는다.
- 관련: ADR-0019, ADR-0031(템플릿 내용과 옵션을 대체), ADR-0037, ADR-0039, ADR-0041, ADR-0043
