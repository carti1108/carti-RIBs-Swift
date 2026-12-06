### ADR-0048 뷰 계약을 "상태 하나 + 액션 + 타입 있는 슬롯"으로 코어에 두고, 채널 화면을 범용 클래스로 줄인다
- 상태: 채택
- 날짜: 2026-12-04
- 배경:
  - ADR-0019는 코어가 뷰 계약의 모양을 강제하지 않기로 했다. 기각 이유는 둘이었다. (1) 연관 타입 때문에 `any XxxPresentable`을 쓰기 번거롭다. (2) 자식 화면을 담는 RIB의 `showScreen`/`hideScreen`이 상태로 표현되지 않는다.
  - 두 이유가 모두 풀렸다.
    - 샘플 계약은 `render(state)` + `handle(action)` + `XxxSlot`으로 통일됐다(ADR-0025, ADR-0041).
    - 최소 플랫폼(iOS 17, macOS 14)에서 primary associated type 존재 타입 `any StateViewContract<S, A>`를 쓸 수 있다.
    - 자식 화면은 상태에 넣지 않고 슬롯 메서드로 따로 뺀다.
  - 그런데도 계약 모양이 피처마다 달라 채널 셸은 피처마다 Android·Web 화면 클래스와 팩토리를 한 벌씩 둔다. TodoModular에 8개, 336줄이다. LoggedIn은 Android와 Web이 웹의 브라우저 기록 처리를 빼면 같다. `new-rib` 플랫폼 템플릿(ADR-0045)도 이 클래스들을 만든다.
  - carti-RIBs-KMP는 ADR-0027에서 같은 문제를 코어 계약(`StateView`/`SlotView`)과 범용 채널 화면(`StateChannelView`/`SlotChannelView`)으로 풀었다.
- 결정:
  1. `RIBs` 코어에 공통 뷰 계약을 둔다. 이름은 이 레포 관용(`Presentable`, `ViewControllable`, `XxxViewContract`)을 따른다.
     - `protocol StateViewContract<State, Action>: Presentable, ViewControllable`
       - `var onAction: (@MainActor (Action) -> Void)?`: 인터랙터 활성 구간에만 설정된다. nil이면 입력은 버려진다.
       - `func render(_ state: State)`: 화면 상태 전체를 한 번에 넘긴다.
     - `protocol SlotViewContract<State, Action, Slot>: StateViewContract`
       - `func show(_ child: any ViewControllable, in slot: Slot)`
       - `func hide(_ child: any ViewControllable)`
       - 슬롯에 놓인 자식을 어떻게 보일지(겹칠지, 나란히 둘지)는 플랫폼 뷰가 정한다.
  2. 피처 계약은 이 프로토콜의 typealias다.
     - 예: `typealias LoggedOutViewContract = StateViewContract<LoggedOutViewState, LoggedOutViewAction>`
     - `XxxPresentableListener`와 `showXxx`/`hideXxx` 메서드는 없앤다.
     - 인터랙터는 `didBecomeActive`에서 `presenter.onAction`을 설정하고, `willResignActive`에서 nil로 지운다.
  3. `RIBsChannel`에 범용 `StateChannelViewControllable<State, Action>`과 `SlotChannelViewControllable<State, Action, Slot>`을 둔다.
     - 둘 다 `ChannelViewControllable`(ADR-0047)을 상속한다.
     - `ChannelViewControllable`은 계약을 따르지 않는 앱이 상속해 쓰는 기반 클래스로 남는다.
  4. Web과 Android는 같은 채널 화면을 쓴다.
     - 피처마다 있던 플랫폼별 화면 모듈을 채널 팩토리 한 벌로 합친다.
     - `new-rib`의 `--android`/`--web`은 `--channel <소스>` 하나로 바뀐다.
  5. 화면별 플랫폼 동작은 셸이 맡는다.
     - 웹 브라우저 기록은 TS 셸이 처리한다. `LoggedIn.detail`이 mount되면 `pushState`를 하고, `popstate`가 오면 닫기 액션을 보낸다.
  6. 직접 호출 셸(`RIBsSwiftUI`·`RIBsUIKit` 어댑터)도 같은 계약을 구현한다.
  7. 코어는 계약 모양을 강제하지 않는다. 명령형 계약은 `ChannelViewControllable`을 직접 상속해 쓸 수 있다. 샘플, `new-rib`, 문서는 이 ADR의 계약을 기본 경로로 쓴다.
  8. 계약의 개념은 KMP ADR-0027과 같고, 이름은 각 레포 관용을 따른다.
     - 개념을 바꾸면 먼저 바꾸는 쪽이 다른 레포에 이슈를 연다(ADR-0042와 같은 방식).
     - 이름 대응은 `docs/architecture.md`에 표로 둔다.

       | 개념 | Swift | KMP |
       |---|---|---|
       | 상태 계약 | `StateViewContract` | `StateView` |
       | 슬롯 계약 | `SlotViewContract` | `SlotView` |
       | 액션 받기 | `onAction` 클로저 | `actions: ActionListener` |
       | 자식 배치 | `show(_:in:)`, `hide(_:)` | `show(child, slot)`, `hide(child)` |
       | 범용 채널 화면 | `StateChannelViewControllable`, `SlotChannelViewControllable` | `StateChannelView`, `SlotChannelView` |
- 고려했던 대안:
  (1) 코어는 그대로 두고 `new-rib` 템플릿만 다듬기: 변화가 가장 작다. 대신 화면 클래스가 피처 × 플랫폼 수만큼 남는다. 기각.
  (2) bridge-gen이 화면별 클래스를 생성하기: 손으로 쓰는 코드는 없어진다. 대신 생성물과 플랫폼 모듈이 그대로 남고, 계약 모양이 다양하면 생성 규칙이 커진다. 기각.
  (3) 계약을 `RIBsChannel`에만 두기: 코어는 바뀌지 않는다. 대신 피처 Interface 모듈이 채널 라이브러리에 의존하게 되고, SwiftUI 어댑터가 같은 계약을 쓸 수 없다. 기각.
  (4) KMP와 이름까지 맞추기: 두 구현을 오가며 읽기 쉽다. 대신 이 레포가 따르는 RIBs-iOS 이름(`Presentable`, `ViewControllable`)과 Swift API 관용(클로저 속성, 인자 레이블)에서 벗어난다. 대응 표로 충분하다. 기각.
- 결과:
  - `RIBs`에 공개 API가 더해지고 `RIBsChannel`과 `new-rib`은 호환이 깨진다(0.4.0). 0.3 사용처는 계약과 채널 화면을 다시 옮긴다.
  - 샘플의 모든 피처 계약, 인터랙터, SwiftUI 어댑터, TS 셸 라우팅이 바뀐다. Web·Android 화면 모듈은 사라진다.
  - bridge-gen은 `XxxViewState`·`XxxViewAction`·`XxxSlot` 이름 규칙으로 읽으므로 그대로다.
  - ADR-0019의 "코어에 두지 않는다"를 대체한다. "모양을 강제하지 않는다"는 남는다.
  - ADR-0025의 "`showScreen`/`hideScreen`은 그대로 둔다"를 대체한다.
  - ADR-0042 결과의 "KMP는 아직 `hasChildSlots`를 낸다"는 지금은 맞지 않다. KMP도 스키마 `version` 3과 `slots`를 낸다.
- 관련: ADR-0001, ADR-0019, ADR-0025, ADR-0030, ADR-0041, ADR-0042, ADR-0045, ADR-0047, 이슈 #77, carti-RIBs-KMP ADR-0027·ADR-0028
