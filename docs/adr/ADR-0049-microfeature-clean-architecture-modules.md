### ADR-0049 TodoModular를 화면 µFeature와 `Core/{Domain, Data, Infrastructure}/<영역>` 계층 모듈로 나눈다
- 상태: 채택
- 날짜: 2026-12-06
- 배경:
  - 지금 공유 패키지는 공통 모듈 두 개와 화면 4개로 되어 있다(ADR-0024, ADR-0032).
    - `TodoCore`: `Todo`, `TodoStore`, `TodoRepository`, `AuthService`, `AuthResult`, `DelayedAuthService`, `TodoClock`, `TaskSleepClock`
    - `TodoData`: `HTTPTransport`, `BearerTokenTransport`, `ProblemDetails`, `TodoAPIClient`, `RemoteTodoRepository`, `SampleTodoServer`
    - 화면: LoggedOut, LoggedIn, TodoList, TodoDetail. 각각 Interface·Impl·Testing·Tests.
  - 클린 아키텍처 계층이 모듈로 드러나지 않는다. `TodoCore`에 엔티티, 저장소 프로토콜, 인증 구현, 시계 구현이 섞여 있고, `TodoData`에는 HTTP 공용 부품과 할 일 API 해석이 함께 있다. 화면 Interactor는 UseCase 없이 `TodoRepository`·`AuthService`·`TodoStore`를 직접 쓴다.
  - 이 라이브러리로 만드는 앱의 모듈 구조를 carti-marketplace `apple-dev:microfeature-clean-architecture` 스킬로 정했다(커밋 `da4ba76`). TodoModular는 이 라이브러리의 피처 모듈 견본(ADR-0024)이므로 그 구조를 따라야 길잡이가 된다.
  - 참고한 구조: Tuist TMA(µFeature 5타깃), YoungHaYou/tuist-layer-rules(feature → domain만, feature → data 금지), Ethan Parker의 Clean Architecture 연재(Domain ← Data ← Remote). 화면 피처 안에 Data를 두는 레퍼런스는 찾지 못했다.
- 결정:
  1. **영역은 셋이다.** `Features/`는 Presentation 계층으로 화면 하나가 µFeature 하나다. `Core/`는 Presentation을 뺀 클린 아키텍처 계층 전부다. `App/`은 조립 모듈 `TodoAppRoot` 하나다.
  2. **화면 µFeature는 다섯 타깃이다.** `Feature<화면>Interface`, `Feature<화면>`, `Feature<화면>Testing`, `Feature<화면>Tests`는 공유 패키지에, `Example`은 플랫폼 쪽 화면 폴더에 둔다(iOS `Features/<화면>/Example`, Android `feature/<화면>/demo`, Web `features/<화면>/demo`). 공유 패키지는 여러 플랫폼이 쓰므로 앱 타깃을 둘 수 없다.
  3. **Core는 계층 먼저, 그 안에서 업무 영역 또는 기술 단위로 나눈다.** 모듈 이름은 `<영역><계층>`이다.

     ```
     Core/
     ├── Domain/           AuthDomain, TodoDomain
     ├── Data/             AuthData, TodoData
     ├── Infrastructure/   AuthInfrastructure, TodoInfrastructure, NetworkInfrastructure, TimeInfrastructure
     └── Testing/          AuthTesting, TodoTesting, NetworkTesting
     ```

  4. **import 규칙.**
     - 화면 Interface·Impl → `RIBs`, 쓰는 영역의 `<영역>Domain`, 자식 화면 Interface, `PresentationCommon`(생기면). Data·Infrastructure는 import하지 않는다.
     - `<영역>Domain` → 다른 `<영역>Domain` 한 방향만. Infrastructure를 모른다. 바깥 기능이 필요하면 의존 프로토콜을 선언한다.
     - `<영역>Data` → 자기 Domain. DataSource 프로토콜과 DTO를 선언한다.
     - `<영역>Infrastructure` → 자기 Data·Domain, 기술 Infrastructure. DataSource와 의존 프로토콜을 구현한다(Infrastructure → Data).
     - 업무 영역 사이 연결(Todo 요청에 인증 토큰 붙이기)은 `TodoAppRoot`에서만 한다.
     - 화면 Tests는 `<영역>Testing`만 쓰고 `<영역>Data`·`<영역>Infrastructure`를 import하지 않는다.
  5. **UseCase는 화면 동작마다 하나 만든다.** Repository 호출을 그대로 넘기기만 해도 만든다. 공개 메서드는 `execute` 하나다. 프로토콜과 `<이름>UseCaseImpl`은 같은 Domain 모듈에 둔다. 화면 Interactor는 UseCase만 받는다.
  6. **타입 변환은 두 번이다.** DTO → Entity는 Data에서, Entity → ViewState는 화면 Interactor에서 한다. DTO는 Data에 두고 `Decodable`·`Encodable`만 채택한다. 중간 Data Model은 두지 않는다.
  7. **Foundation은 Infrastructure 계층에서만 import한다.** `FoundationEssentials`(Apple 플랫폼에서는 `Foundation`)를 쓰는 곳은 이름이 `Infrastructure`로 끝나는 모듈뿐이다. Domain·Data·화면은 Foundation 없이 둔다(ADR-0004).
  8. **공유 상태는 Data 캐시에 두고, 수명은 그 인스턴스를 만든 RIB을 따른다.** 할 일 목록과 완료 여부는 `TodoRepositoryImpl`의 캐시가 갖는다. `TodoAppRoot`가 LoggedIn을 만들 때마다 새 `TodoRepositoryImpl`을 만들어 UseCase로 감싸 넘기고, LoggedIn Component가 그것을 `shared`로 고정해 TodoList·TodoDetail에 넘긴다. 화면은 관찰 UseCase(`execute() -> AsyncStream`)로 구독한다. 로그아웃으로 LoggedIn이 떨어지면 캐시도 사라진다. 로딩·오류 같은 화면 상태는 각 Interactor, 열린 상세 같은 흐름 상태는 LoggedIn Interactor가 갖는다.
  9. **플랫폼 기능은 기술 Infrastructure가 프로토콜로 선언한다.** `NetworkInfrastructure`의 `HTTPTransport`(`ShellProvided`)를 세 플랫폼이 구현한다. 요청 생성·JSON 해석·오류 분류는 `TodoInfrastructure`에 남는다(ADR-0032의 이유 그대로).
  10. **Testing과 Tests.** `Testing`에는 자기 모듈이 공개한 계약의 대역만 둔다. 부모 화면 테스트가 쓰는 자식 Buildable 대역은 자식의 `Testing`에 둔다. Core 대역은 영역마다 하나(`<영역>Testing`)에 UseCase Stub·Spy, Repository Fake, DataSource Fake, 샘플 Entity를 둔다. `Tests`는 아무도 의존하지 않는다.
  11. **지금 코드의 자리.**

      | 지금 | 새 자리 |
      |---|---|
      | `Todo` | `TodoDomain` |
      | `TodoRepository`, `TodoRepositoryError` | `TodoDomain`(`TodoRepository`, `TodoError`) + 동작별 UseCase(불러오기, 관찰, 토글, 추가, 완료 목록 복원 등) |
      | `TodoStore` | `TodoData`의 `TodoRepositoryImpl` 캐시. 상태 복원(`RibState`, ADR-0016)은 LoggedIn Interactor가 UseCase로 한다 |
      | `RemoteTodoRepository` | `TodoRepositoryImpl`로 합친다 |
      | `TodoAPIClient` | `TodoInfrastructure`의 `TodoRemoteDataSourceImpl`. DTO와 `TodoRemoteDataSource` 프로토콜은 `TodoData` |
      | `SampleTodoServer` | `TodoInfrastructure` |
      | `AuthService`, `AuthResult` | `AuthDomain`(`SignInUseCase`, `AuthRepository`, `AuthResult`) |
      | `DelayedAuthService` | `AuthData`(`AuthRepositoryImpl`, `AuthRemoteDataSource`) + `AuthInfrastructure`(지연 구현, `TimeInfrastructure` 사용) |
      | `TodoClock`, `TaskSleepClock` | `TimeInfrastructure`. LoggedIn의 세션 타이머는 `AuthDomain`의 관찰 UseCase와 의존 프로토콜로 바꾼다 |
      | `HTTPTransport` 계열, `BearerTokenTransport`, `ProblemDetails`, JSON 변환 | `NetworkInfrastructure`. 토큰은 `TokenProvider` 프로토콜로 받는다 |
      | `TodoCoreTesting`의 가짜 | `AuthTesting`, `TodoTesting`, `NetworkTesting` |
      | `TodoShellTesting`, `TodoChannelBench` | 이름을 두고 의존만 새 모듈로 바꾼다 |

- 고려했던 대안:
  (1) **화면 피처 안에 Domain·Data·Infrastructure를 두기**: 화면 하나만 쓰는 도메인이 그 화면 폴더에 모인다. 대신 TodoList와 TodoDetail처럼 같은 도메인을 쓰는 화면이 서로의 계층을 참조하거나 공유 영역으로 올려야 해서, 계층이 화면 폴더와 공유 폴더 두 곳에 흩어진다. 화면은 Presentation 한 계층이고 업무 영역은 화면과 1:1이 아니어서 기각했다. 찾아본 레퍼런스에도 이 모양은 없었다.
  (2) **업무 영역(`Domains/`)과 비즈니스 없는 기술 부품(`Core/`)을 따로 두기**: 기술 부품(HTTP 전송, JSON, 시계 구현)은 클린 아키텍처로 보면 Infrastructure다. 따로 두면 같은 계층이 두 이름으로 갈린다. 하나의 `Core`로 합쳐 기각했다.
  (3) **Core를 영역 먼저 나누기(`Core/Todo/{Domain, Data, Infrastructure}`)**: 영역 하나가 한 폴더에 모인다. 대신 Network·Time처럼 업무가 없는 부품도 영역처럼 다뤄야 하고, 폴더 경로로 계층 규칙을 검사할 수 없다. 기각했다.
  (4) **Repository를 그대로 넘기는 동작은 UseCase 생략**: 얇은 UseCase가 줄어든다. 대신 "화면은 UseCase만 안다"에 예외가 생기고, 규칙이 생기는 순간 화면 코드를 고쳐야 한다. 기각했다.
  (5) **`DomainInterface`와 `Domain`(Impl) 분리**: 화면이 `*UseCaseImpl`을 import하는 것까지 컴파일러로 막는다. 대신 영역마다 모듈이 하나 는다. Impl은 Repository 구현을 받아야 만들 수 있고 화면은 그것을 얻을 수 없어 실제로 만들 수 없다. 기각했다.
  (6) **Data → Infrastructure 방향(지금 방식)**: Data가 HTTP·JSON 부품을 가져다 쓴다. 대신 Data가 Infrastructure에 묶이고 Foundation이 Data까지 올라온다. DataSource 프로토콜을 Data가 선언하는 쪽으로 기각했다.
  (7) **도메인 데이터를 부모 RIB의 스트림으로 내려 주기**: RIB 방식 그대로이고 수명이 자연스럽게 RIB에 묶인다. 대신 서버·저장소와 동기화하면 진실의 원천이 둘(부모 스트림과 Repository)이 된다. 수명은 인스턴스를 만드는 위치로 묶을 수 있어 기각했다.
  (8) **DTO → Data Model → Entity 3단 변환**: 출처가 여럿이어도 공통 모델 하나로 맞춘다. 대신 변환이 하나 더 는다. 출처마다 DTO를 두면 충분해 기각했다.
  (9) **`TodoData` 한 모듈에만 Foundation 허용(ADR-0032 유지)**: 데이터 계층이 여러 모듈로 나뉘면 이 예외가 가리키는 모듈이 계속 바뀐다. 계층 이름으로 허용하면 경계 검사가 접미어 하나로 끝난다. Wasm 크기 비용은 Foundation을 링크하느냐로 정해지고 모듈 수와 상관없다.
- 결과:
  - 화면은 Domain만 보고 다시 빌드된다. Data·Infrastructure를 고쳐도 화면은 다시 컴파일되지 않는다.
  - 모듈 수가 는다. 지금 6개(`TodoCore`, `TodoCoreTesting`, `TodoData`, `TodoShellTesting`, `TodoAppRoot`, `TodoChannelBench`)와 화면 16개에서, Core 11개(Domain 2, Data 2, Infrastructure 4, Testing 3)와 화면 16개, 조립·셸·측정 3개가 된다.
  - 화면 Interactor가 받는 의존이 Repository·Service에서 UseCase로 바뀐다. 화면 테스트는 `<영역>Testing`의 UseCase 대역을 쓴다.
  - LoggedIn의 상태 복원(완료 표시, 열린 상세)은 UseCase를 거친다. 복원 순서 규칙(목록을 불러온 뒤 상세를 연다, ADR-0032)은 유지한다.
  - 경계 검사 스크립트(ADR-0028)의 규칙을 결정 4·7로 바꾼다. 검사 방식(import 문 읽기)은 그대로다.
  - `new-rib` 피처 모드(ADR-0029, ADR-0045)는 화면 타깃만 만든다. Core 모듈을 만드는 옵션은 후속으로 남긴다.
  - `LoginShared`를 쓰는 기본 샘플(ADR-0008)은 바뀌지 않는다.
  - 대체: ADR-0024의 "공통 모듈 `TodoCore`", "Impl은 자기 Interface, 자식 Interface, `TodoCore`만 import한다", "`FeatureXxxTesting`의 자식 Buildable 대역". ADR-0032의 "`TodoData`만 `FoundationEssentials`를 import한다", "`TodoRepository`는 `TodoCore`에 둔다", 데이터 계층의 층 구성(`TodoAPIClient`·`RemoteTodoRepository`).
- 관련: ADR-0004, ADR-0005, ADR-0008, ADR-0016, ADR-0024, ADR-0028, ADR-0029, ADR-0032, ADR-0044, ADR-0045
