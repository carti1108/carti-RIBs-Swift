# TodoModular (µFeature 샘플)

로그인 → 할 일 목록 → 상세 흐름을 피처마다 Interface·Impl·Testing 모듈로 나눈 샘플입니다(ADR-0024). RIB 트리와 Core 계층(Domain·Data·Infrastructure)은 공유 패키지 하나에 두고, iOS·웹·Android가 화면만 따로 그립니다(ADR-0049).

| 위치 | 내용 |
|---|---|
| [Shared](Shared/Package.swift) | 공유 Swift 패키지. 화면 피처(`Features/`), Core 계층(`Core/{Domain,Data,Infrastructure,Testing}/<영역>`), 루트(`TodoAppRoot`) |
| [iOS](iOS/README.md) | SwiftUI 앱(Tuist), 피처별 Example 앱, `URLSession` 전송 |
| [Web](Web/README.md) | Wasm + React 앱, 피처별 데모 페이지, `fetch` 전송 |
| [Android](Android/README.md) | Compose 앱, 피처별 데모 앱, `HttpURLConnection` 전송 |

## 공유 패키지

| 모듈 | 내용 |
|---|---|
| `FeatureXxxInterface` | 부모가 아는 것: 빌더 프로토콜, 리스너, 뷰 계약(상태·액션) |
| `FeatureXxx` | RIB 구현(Interactor·Router·Builder) |
| `FeatureXxxTesting` | 다른 피처 테스트가 쓰는 가짜 빌더와 뷰 |
| `PresentationCommon`(`Testing`) | 화면 피처가 함께 쓰는 표현 계층 도구와 테스트 대역 |
| `<영역>Domain` | 엔티티, 저장소 프로토콜, UseCase(`Todo`, `TodoRepository`, `SignInUseCase` 등). Foundation 없음 |
| `<영역>Data` | 저장소 구현, DataSource 프로토콜, DTO(`TodoRepositoryImpl`, `TodoDTO`). 자기 영역 Domain만 앎 |
| `<영역>Infrastructure` | DataSource 구현(`TodoRemoteDataSourceImpl`, `DelayedAuthRemoteDataSource`). Foundation은 여기서만 씀 |
| `NetworkInfrastructure`, `TimeInfrastructure` | 영역 없는 기술 부품. `HTTPTransport`, `BearerTokenTransport`, `SleepClock`. `RIBsChannel`(셸 기능 표시)을 씀(ADR-0043) |
| `<영역>Testing` | 영역의 가짜(`FakeTodoRepository`, `FakeAuthRemoteDataSource`, `ManualClock`) |
| `TodoAppRoot` | 피처와 Core 구현을 조립하는 루트 RIB과 `TodoApp` |

영역은 `Auth`, `Todo`입니다.

```sh
cd Samples/TodoModular/Shared
swift build && swift test
```

## 할 일 API

`TodoInfrastructure`는 `NetworkInfrastructure`의 `HTTPTransport` 프로토콜 하나로 요청을 보냅니다. 플랫폼마다 구현이 다릅니다(ADR-0033). 이 프로토콜은 셸 기능(`ShellProvided`)이라 웹·Android에서는 bridge-gen이 만든 `HTTPTransportChannelProxy`가 앱 채널로 셸의 처리를 부릅니다(ADR-0043).

| 플랫폼 | 전송 | 서버를 주지 않으면 |
|---|---|---|
| iOS | `URLSessionHTTPTransport` | 앱 안의 샘플 서버 |
| 웹 | TS `fetchHTTPTransport`(`fetch`, 앱 채널) | 같은 출처의 정적 JSON |
| Android | Kotlin `HttpUrlConnectionTransport`(앱 채널) | 앱 안의 샘플 서버 |

- 쓰기 요청(추가·수정·삭제), Bearer 토큰, RFC 9457 Problem Details 오류 본문은 ADR-0034에 있습니다.
- 전송을 `BearerTokenTransport`로 감싸면 401을 받았을 때 토큰을 한 번 갱신해 다시 보냅니다. 그래도 401이면 목록이 로그인 화면으로 돌아가게 합니다(ADR-0036). 샘플 앱은 토큰을 쓰지 않아 감싸지 않습니다.
- 서버에 닿지 못하거나 CORS로 막히면 `unreachable`입니다. 웹에서 CORS 실패와 네트워크 실패는 구분되지 않습니다([빌드 문서](../../docs/building.md)).

## 새 피처 만들기

`new-rib` 플러그인의 `--feature`가 이 구조대로 Interface·Impl·Testing·Tests를 만들고, `--channel`이 Web·Android가 같이 쓰는 채널 뷰 팩토리를 만듭니다([저장소 README](../../README.md#새-rib-만들기), ADR-0029, ADR-0031). 모듈 경계는 `scripts/check-sample-boundaries.sh`가 검사합니다(ADR-0028).
