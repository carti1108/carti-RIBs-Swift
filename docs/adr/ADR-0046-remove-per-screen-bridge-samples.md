### ADR-0046 Web·Android Login 샘플과 화면별 브리지 코드를 지우고, Login 샘플은 iOS 직접 호출 예시로만 남긴다
- 상태: 채택
- 날짜: 2026-12-03
- 배경:
  - Login 샘플은 `LoginShared` 트리를 세 플랫폼에서 그린다. Web·Android는 화면마다 브리지를 둔다.
    - WebLogin: BridgeJS(ADR-0022)
    - AndroidLogin: swift-java(ADR-0021)
  - 다른 언어 셸은 앱 채널 하나로 잇기로 정했다(ADR-0037). TodoModular가 같은 흐름(로그인 → 목록 → 상세)을 채널로 보여 준다.
  - `new-rib`도 화면별 브리지를 더 만들지 않는다(ADR-0045). 그래서 저장소에 경계 방식이 두 가지 남아 문서와 판단 기준이 갈린다.
  - 화면별 브리지만을 위해 남은 비용이 있다.
    - CI Android 잡이 swift-java를 빌드하고, Web 잡이 WebLogin을 빌드한다.
    - swift-java는 Windows 호스트에서 빌드되지 않는다.
    - 실험 패키지 2개가 남아 있다.
  - 라이브러리 쪽에도 화면별 브리지에만 쓰는 타입이 남아 있다.
    - `RIBsWeb`에는 `WebScreenSlot`과 루트용 `WebViewHost`가 있다. 슬롯은 WebLogin만 쓴다. TodoModular Web은 루트 화면을 들고 있기만 하는 데 `WebViewHost`를 쓴다.
    - `RIBsAndroid.AndroidScreenSlot`은 AndroidLogin만 쓴다.
    - 채널 셸에서는 자식 배치를 화면 id 트리로 한다(ADR-0041).
- 결정:
  1. `Samples/WebLogin`과 `Samples/AndroidLogin`을 지운다. `LoginShared`와 `iOSLogin`은 직접 호출(코어와 같은 언어 셸)을 보여 주는 가장 작은 예시로 남긴다.
  2. 다른 언어 셸 예시는 TodoModular(Web·Android) 하나로 둔다.
  3. 실험 패키지 `Spikes/swift-java-loggedout`, `Spikes/bridgejs-loggedout`를 지운다. 결과는 ADR-0021·0022와 git 기록에 남아 있다.
  4. 라이브러리 정리: 둘 다 공개 API를 지우는 변경이라 0.3.0 변경 기록에 적는다.
     - `RIBsWeb` 제품과 타깃, 테스트, API 덤프를 지운다. TodoModular Web이 쓰던 `WebViewHost`는 샘플 support 모듈의 `HostRootViewHost`로 옮긴다. 채널 셸에서는 루트 화면을 DOM에 붙이지 않아 화면을 들고만 있으면 된다.
     - `RIBsAndroid`에서 `AndroidScreenSlot`과 그 테스트를 지운다.
  5. 문서와 CI
     - AndroidLogin README의 툴체인 준비, Gradle 설정, Windows 빌드 설명 중 TodoModular에도 맞는 내용을 TodoModular Android README로 옮긴다.
     - `docs/building.md`에서 swift-java·WebLogin 관련 절과 행을 정리한다.
     - CI에서 두 샘플의 빌드 단계, 경로 필터, 캐시 경로를 뺀다.
  6. 화면별 브리지 ADR 4개(ADR-0020·0021·0022·0023)의 상태를 `대체됨(ADR-0037, ADR-0046)`으로 바꾼다.
- 고려했던 대안:
  1. **두 샘플을 채널로 옮기기**: 세 플랫폼이 계속 같은 작은 예시를 갖는다. 대신 TodoModular와 같은 내용을 두 벌 유지하고, 코덱·스토어·디스패처 생성물도 두 벌이 된다.
  2. **그대로 두기**: 화면별 브리지 예시가 남는다. 대신 `new-rib`이 지원하지 않는 구조를 유지해야 하고, 경계 방식이 둘로 갈린 채 남는다. 비용은 배경에 적은 그대로 계속 든다.
  3. **`RIBsWeb`은 남기기**: 채널 없이 Swift가 DOM을 직접 다루는 앱이 쓸 수 있다. 대신 TodoModular Web이 쓰는 10줄 남짓한 `WebViewHost` 하나를 위해 공개 제품을 유지하게 된다. 그런 앱이 생기면 다시 더한다.
- 결과:
  - 다른 언어 셸 예시와 문서가 채널 하나로 정리된다. 저장소에서 swift-java 의존이 사라진다. BridgeJS는 TodoModular Web의 채널 함수 두 개에만 남는다(ADR-0037).
  - CI Android 잡에서 swift-java 빌드가, Web 잡에서 WebLogin 빌드가 빠진다.
  - 공개 API가 줄어든다(`RIBsWeb` 제품, `AndroidScreenSlot`). 0.3.0에서 호환이 깨지는 변경으로 적는다.
  - Web·Android에서 RIB 트리를 가장 작게 보여 주는 예시가 없어진다. TodoModular의 피처 데모 앱(`feature/<f>/demo`, Web `FeatureDemo`)이 그 역할을 대신한다.
- 관련: ADR-0009, ADR-0010, ADR-0013, ADR-0020, ADR-0021, ADR-0022, ADR-0023, ADR-0037, ADR-0041, ADR-0045
