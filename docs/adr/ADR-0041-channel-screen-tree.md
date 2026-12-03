### ADR-0041 채널 화면은 id 트리로 배치하고, 셸은 생성 스토어의 상태 트리 하나로 그린다
- 상태: 채택
- 날짜: 2026-12-03
- 배경:
  - ADR-0039 결정 6은 자식 자리를 #46 전까지 Swift 슬롯이 정하게 두었다. Web은 Swift가 DOM 요소를 만들고 `data-screen-id`·`data-slot-of`·`data-slot`으로 셸이 찾게 했고, 문서 밖 요소는 숨긴 보관 영역(parking)에 넣었다. Android는 화면 트리(JSON)의 `child` 노드에 `channelScreenId`를 실어 Kotlin이 채널 상태를 찾게 했다.
  - 그래서 채널 화면마다 상태는 채널로, 배치는 플랫폼별 다른 통로로 오갔다. 셸은 화면 하나를 그리려면 두 통로를 맞춰야 했고, Web은 화면마다 React 루트를 따로 만들었다.
  - RIBs는 부모가 뷰를 보여 주기 전에 자식을 붙인다(didBecomeActive에서 자식 attach). 자식의 `mount`가 부모보다 먼저 나갈 수 있다.
- 결정:
  1. `mount`의 `parentId`·`slot`으로 배치를 정한다. `ChannelScreen`은 활성(`setActive`)과 배치(`placeAtRoot`, `place(in:slot:)`, `removeFromParent`)를 따로 받고, 둘 다 맞고 부모가 올라가 있을 때만 `mount`한다.
  2. 부모가 올라가면 기다리던 자식을 만든 순서대로 올린다. 부모가 내려가면 자식부터 깊은 순서로 `unmount`한다. 다른 슬롯으로 옮기면 `unmount` 뒤 새 자리로 `mount`한다. 올라갈 때 마지막 상태를 `render`로 다시 보낸다.
  3. 슬롯은 피처 Interface의 `enum <Feature>Slot`(연관값 없음, raw 타입은 없거나 String)으로 선언한다. bridge-gen이 읽어 스키마 `slots`와 TS·Kotlin 슬롯 타입을 만든다. `ViewControllable` 메서드로 자식 여부를 추론하던 방식은 없앤다.
  4. bridge-gen은 ADR-0039 결정 3의 피처 뷰 인터페이스·디스패처 대신 상태 트리 스토어(TS `createChannelStore`, Kotlin `ChannelStore`)를 만든다. 스토어는 화면 id 트리, 화면별 마지막 상태, 부모의 슬롯별 자식 id를 들고, 메시지 하나를 반영할 때마다 구독자에게 알린다. 선언하지 않은 슬롯으로 온 `mount`는 오류다.
  5. 셸은 스토어로 트리 하나를 그린다(Web React 트리 하나, Android Compose 트리 하나). 부모 뷰는 슬롯의 자식 id를 받아 그리고, 자식이 어떤 피처인지는 모른다. 상세가 목록을 가릴지 옆에 둘지는 셸 뷰가 정한다(ADR-0030).
  6. Swift는 채널 화면의 플랫폼 요소를 만들지 않는다. Web의 DOM 자리·parking·`data-slot-of`, Android의 `channelScreenId` 노드와 채널 화면용 화면 등록부를 없앤다. Android 화면 트리(JSON)에는 루트의 데모 이벤트만 남는다.
- 고려했던 대안:
  (1) Swift가 DOM 요소·JSON 노드로 자리를 계속 정하기(ADR-0039 결정 6 유지): 상태와 배치가 다른 통로로 와서 셸이 둘을 맞춰야 한다. Web은 화면마다 React 루트가 생겨 부모·자식이 한 트리에서 그려지지 않는다.
  (2) 셸이 화면별 이벤트(`mount`·`render`·`unmount`)를 받아 직접 트리를 짜기(디스패처 유지): 트리 정리(부모가 내려가면 자식 지우기)와 슬롯 검사를 앱마다 손으로 써야 한다. 생성 스토어가 한 번 하면 된다.
  (3) 자식 `mount`를 부모와 상관없이 바로 보내고 셸이 부모를 기다리기: 셸마다 대기 목록이 필요하고, 부모 없이 남은 자식을 언제 버릴지 셸이 정해야 한다. 순서를 코어 한 곳에서 정한다.
  (4) 슬롯을 피처 이름이 고정된 필드로 두기(예: LoggedIn `list: TodoList`): 부모 계약이 자식 피처를 알게 된다. 슬롯 이름만 두고 그 자리에 무엇이 올지는 조립 쪽이 정한다.
  (5) LoggedIn 슬롯 하나(`content`)에 맨 위 화면만 두기: 상세를 목록 옆에 두는 셸(태블릿)을 만들 수 없다. `list`·`detail` 두 자리로 두고 가릴지는 셸이 정한다.
- 결과:
  - TodoModular Web·Android의 LoggedIn → TodoList → TodoDetail이 id 트리로 그려진다. Web `prepareChannelHost`·`prepareChannelSlot`·`SlotRenderer`·`PlaceholderScreen`, Android `BridgedScreen`·`ScreenContext`·`ScreenRegistry`·`PlaceholderScreen`·`PlaceholderScreenHandle`, Kotlin `channelScreenId`·`ComposeFeatureView`가 없어졌다.
  - 피처 데모(LoggedIn)는 자리표시 화면 대신 가짜 의존성으로 만든 실제 목록·상세를 붙인다. 자리표시는 채널 화면이 아니라 id 트리에 놓을 수 없다.
  - 생성 TS·Kotlin은 디스패처 대신 스토어를 포함한다. 테스트용 계약의 생성 스토어는 node와 Kotlin JVM 테스트가 직접 돌린다.
  - `new-rib --connect` 템플릿이 만드는 화면별 브리지 화면(Web `WebScreen`, Android `BridgedScreen`)은 루트·부모 슬롯에 놓을 수 없다. Android `BridgedScreen`은 샘플에서 지웠고 Web `WebScreen`은 남아 있다. 템플릿은 채널 화면으로 따로 바꾼다.
  - ADR-0039 결정 3(피처 뷰 인터페이스·디스패처 생성)과 결정 6(Swift 슬롯 배치)을 이 ADR이 대체한다. 결정 1·2·4·5는 그대로다.
- 관련: ADR-0025, ADR-0030, ADR-0037, ADR-0039
