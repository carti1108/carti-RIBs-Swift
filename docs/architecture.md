# 구조

이 레포가 무엇을 공유하고 경계를 어디에 두는지 적는다. 용어는 [용어집](glossary.md)을 따른다.

## 목표

1. 셸(뷰, 셸 기능 구현, 앱 진입점)을 뺀 모든 로직을 모든 플랫폼에서 공유한다.
2. 아키텍처는 RIBs다. 이름과 생명주기 순서는 uber/RIBs-iOS를 따른다(ADR-0001).
3. 코어와 셸의 경계는 Crux를 참고한다.

## 레퍼런스별 범위

| 레퍼런스 | 따르는 것 |
|---|---|
| [uber/RIBs-iOS](https://github.com/uber/RIBs-iOS) | RIB 트리, 생명주기(활성·비활성, attach·detach 순서), 라우팅, DI(`Component`) |
| [Crux](https://github.com/redbadger/crux) | 코어와 셸의 경계: 메시지 채널, 계약에서 생성한 타입, 셸 기능, 코어 테스트 방식 |

둘이 부딪히는 곳은 자식 뷰 배치다. RIBs-iOS에서는 Router가 자식 뷰를 부모 뷰에 직접 붙인다. 채널을 쓰는 셸에서는 Router가 화면 id 트리(어느 화면이 어느 부모의 어느 슬롯에 있는지)만 정하고, 실제 배치는 셸이 한다(ADR-0041).

## 대응표

| Clean Architecture | Crux | 이 프로젝트 | 위치 |
|---|---|---|---|
| Domain, UseCase | core | Interactor, 상태 | 공유 |
| Repository 프로토콜·구현 | core | 같음 | 공유 |
| OS API 경계 프로토콜 | effect·capability | 셸 기능(`ShellProvided`) | 공유 |
| 그 구현 | shell의 effect 처리 | 셸 기능 구현 | 플랫폼별 |
| View | shell 화면 | 뷰 | 플랫폼별 |
| Composition Root | shell 진입점 | 앱 조립 | 플랫폼별 |

- 셸 기능은 Data 계층 가운데 OS API를 부르는 부분뿐이다. 응답 해석, 재시도, 토큰 갱신, 캐시는 공유 코어에 둔다. 샘플의 `HTTPTransport`(셸 기능)와 `TodoAPIClient`·`BearerTokenTransport`·`TodoRepositoryImpl`(공유)이 이 경계를 보여 준다(ADR-0032, ADR-0043, ADR-0049).
- 코어 테스트는 Crux처럼 나간 셸 기능 호출을 모으고 응답을 넣어 확인한다. 기록기는 bridge-gen이 셸 기능마다 생성한다(ADR-0044).

## 직접 호출과 채널

| 셸 | 연결 | 이유 |
|---|---|---|
| 코어와 같은 언어(Swift): iOS, macOS | 직접 호출. 뷰가 Swift 계약을 구현하고, 셸 기능도 Swift로 구현해 주입한다 | 변환 비용이 없고 타입이 그대로 맞는다 |
| 다른 언어: Web(TS), Android(Kotlin) | 앱당 채널 하나로 JSON 메시지를 주고받는다(ADR-0037). 화면 상태·액션, 화면 트리, 셸 기능 요청·응답이 모두 이 채널로 오간다 | 셸이 구현할 것이 문자열 보내기·받기 두 함수로 고정된다. 메시지 타입은 bridge-gen이 계약에서 생성한다 |

- wire 형식은 [wire-format.md](wire-format.md), 생성기 입력이 되는 스키마는 [schema-json.md](schema-json.md)에 있다.
- 같은 wire를 carti-RIBs-KMP도 쓴다. KMP는 반대로 Kotlin 셸(Android·JS)에서 직접 호출하고 Swift 셸에서 채널을 쓴다.

## 뷰 계약 이름

뷰 계약 개념은 carti-RIBs-KMP와 같고 이름은 각 언어 관용을 따른다(ADR-0048, KMP ADR-0028).

| 개념 | Swift | KMP |
|---|---|---|
| 상태 계약 | `StateViewContract` | `StateView` |
| 슬롯 계약 | `SlotViewContract` | `SlotView` |
| 액션 받기 | `onAction` 클로저 | `actions: ActionListener` |
| 자식 배치 | `show(_:in:)`, `hide(_:)` | `show(child, slot)`, `hide(child)` |
| 범용 채널 화면 | `StateChannelViewControllable`, `SlotChannelViewControllable` | `StateChannelView`, `SlotChannelView` |

- 코어는 이 모양을 강제하지 않는다. 다른 모양이 필요한 피처는 자기 계약을 둔다(Login 샘플).

## 가져오지 않는 것

- **앱 전체를 리듀서 하나로 처리하는 구조**: 상태와 로직은 RIB마다 Interactor에 둔다. 트리 구조와 활성 구간이 RIBs의 핵심이기 때문이다.
- **바이너리 직렬화**: 채널은 JSON이다. 측정해서 렌더 비용이 문제가 되면 같은 스키마 위에 코덱만 더한다.
- **화면 입력을 셸 기능으로 처리하기**: 클립보드·파일 선택 같은 입력은 뷰가 처리하고, 결과 하나만 `ViewAction`으로 보낸다(ADR-0035).
