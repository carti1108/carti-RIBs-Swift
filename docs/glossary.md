# 용어집

| 용어 | 뜻 |
|---|---|
| 코어 | 모든 플랫폼이 공유하는 Swift 코드. RIB 트리, Interactor, 상태, Repository, 셸 기능 프로토콜이 여기에 있다 |
| 셸 | 코어 바깥에서 플랫폼 언어로 쓰는 부분 전체(뷰, 셸 기능 구현, 앱 진입점). Functional Core, Imperative Shell의 셸이고 Crux의 shell과 같다 |
| 셸 기능 | 셸이 구현하는 프로토콜(HTTP 전송, 보안 저장소 등). Crux의 effect·capability에 해당한다. 코드에서는 역할 이름(`HTTPTransport`, `SecureStorage`)을 쓰고, 마커 프로토콜 `ShellProvided`를 붙인다 |
| `ShellProvided` | bridge-gen이 셸 기능을 알아보는 마커 프로토콜. 이 프로토콜을 따르는 프로토콜마다 채널 프록시, 셸 처리 인터페이스, 테스트 기록기가 생성된다(ADR-0043, ADR-0044) |
| 셸 기능 기록기 | 코어 테스트에서 셸 기능 대신 넣는 생성 타입(`<셸 기능>Recorder`). 나간 호출을 모으고 테스트가 응답을 넣는다(ADR-0044) |
| 계약 | 피처 Interface의 `<F>ViewState`·`<F>ViewAction`과 셸 기능 프로토콜. bridge-gen의 입력이다 |
| 채널 | 코어와 다른 언어 셸이 JSON 메시지를 주고받는 앱당 하나의 통로(ADR-0037). 형식은 [wire-format.md](wire-format.md) |
| 화면 id 트리, 슬롯 | 채널 셸에서 코어가 보내는 화면 배치 정보. 화면마다 부모 id와 부모 안의 자리(슬롯)를 가진다. 실제 배치는 셸이 한다(ADR-0041) |
| 앱 조립 | 플랫폼마다 루트 RIB을 만들고 셸 기능 구현을 주입하는 진입점. Clean Architecture의 Composition Root |

## 이전 용어

| 이전 | 지금 | 비고 |
|---|---|---|
| 호스트 | 셸 | 채택된 ADR(예: ADR-0037)은 고치지 않으므로 "호스트"가 남아 있다. 같은 뜻으로 읽는다. 빌드 문서의 "Windows 호스트"처럼 빌드하는 기계를 뜻하는 "호스트"는 다른 말이다 |
| 포트 | 셸 기능 | wire 필드 이름 `port`는 v1 호환을 위해 그대로 둔다 |

## 쓰지 않는 말

- **포트, 호스트**: 위 대응 참고. 새 문서에서는 쓰지 않는다.
- **DataSource**: UIKit의 `UICollectionViewDataSource`와 겹친다.
- **Gateway**: 셸 기능과 Repository 중 무엇인지 흐려진다.
- **Service**: Android의 `Service` 컴포넌트와 겹친다.
