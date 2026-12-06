# ADR 목록

| 번호 | 제목 | 상태 |
|---|---|---|
| [0001](ADR-0001-uber-ribs-ios-as-reference.md) | uber/RIBs-iOS를 원본으로 삼는다 | 채택 |
| [0002](ADR-0002-swift-concurrency-instead-of-rx.md) | Rx 대신 Swift Concurrency를 쓴다 | 채택 |
| [0003](ADR-0003-main-actor-lifecycle.md) | 생명주기 타입을 @MainActor로 격리한다 | 채택 |
| [0004](ADR-0004-no-foundation-core.md) | 코어는 Foundation 없이 표준 라이브러리만 쓴다 | 채택 |
| [0005](ADR-0005-manual-component-di.md) | 수동 Component DI | 채택 |
| [0006](ADR-0006-opaque-view-controllable.md) | ViewControllable을 불투명한 타입으로 둔다 | 채택 |
| [0007](ADR-0007-ui-adapters.md) | SwiftUI·UIKit 어댑터를 별도 타깃으로 둔다 | 채택 |
| [0008](ADR-0008-login-sample-structure.md) | 로그인 샘플을 Foundation 없는 공유 타깃과 플랫폼 앱으로 나눈다 | 채택 (뷰 계약의 메서드 모양은 ADR-0025로 대체됨) |
| [0009](ADR-0009-web-via-javascriptkit-dom.md) | 웹(Wasm)은 Swift가 JavaScriptKit으로 DOM을 직접 그린다 | 대체됨(ADR-0022) |
| [0010](ADR-0010-android-via-jni-and-main-looper.md) | Android는 손으로 쓴 JNI로 화면 트리 JSON을 Compose에 넘기고, 메인 큐를 메인 Looper에 붙인다 | 대체됨(ADR-0021) |
| [0011](ADR-0011-api-dump-check.md) | 공개 API를 swift-api-digester 덤프로 체크인하고 CI에서 비교한다 | 채택 |
| [0012](ADR-0012-docc-plugin-dependency.md) | 문서는 swift-docc-plugin과 RIBs.docc 카탈로그로 만든다 | 채택 |
| [0013](ADR-0013-web-session-storage-restore.md) | 웹 샘플은 sessionStorage에 RibState를 저장하고 새로고침 때 복원한다 | 채택 |
| [0014](ADR-0014-android-main-queue-spi-self-check.md) | Android 메인 큐 연결은 libdispatch SPI를 유지하고 시작 시 자체검사한다 | 채택 |
| [0015](ADR-0015-sample-root-package-name.md) | 샘플 패키지는 루트 패키지를 디렉터리 이름이 아닌 `RIBs` 이름으로 참조한다 | 채택 |
| [0016](ADR-0016-mount-and-ribstate-as-extensions.md) | `mount`/`RibMount`와 `RibState`를 RIBs-iOS 밖의 확장으로 유지한다 | 채택 |
| [0017](ADR-0017-allow-foundation-essentials.md) | 코어와 공유 모듈에서 FoundationEssentials를 허용한다 | 기각 (범위를 샘플 데이터 계층으로 좁혀 ADR-0032로 채택) |
| [0018](ADR-0018-rib-snapshot.md) | 트리 저장·복원을 `Codable` 기반 `RibSnapshot`으로 바꾼다 | 제안 |
| [0019](ADR-0019-view-contract-shape-not-enforced.md) | 코어는 뷰 계약의 모양을 강제하지 않는다 | 채택 (샘플 통일 여부는 ADR-0025로, 코어에 계약을 두지 않는다는 결정은 ADR-0048로 대체됨) |
| [0020](ADR-0020-per-screen-view-bridge.md) | 플랫폼 뷰 경계는 화면마다 격리 없는 브리지 프로토콜 하나와 핸들 클래스 하나로 둔다 | 대체됨(ADR-0037, ADR-0046) |
| [0021](ADR-0021-android-view-bridge-via-swift-java.md) | Android 뷰 브리지는 swift-java(JNI 모드)로 생성하고 Swift 런타임을 동적 라이브러리로 싣는다 | 대체됨(ADR-0037, ADR-0046) |
| [0022](ADR-0022-web-view-bridge-via-bridgejs.md) | Web 뷰 브리지는 BridgeJS로 생성하고 뷰는 JS가 그린다 | 대체됨(ADR-0037, ADR-0046) |
| [0023](ADR-0023-screen-structure-outside-view-bridge.md) | 화면 구조는 브리지 밖에 두고, 목록 항목은 경계용 값 타입으로 넘긴다 | 대체됨(ADR-0037, ADR-0046) |
| [0024](ADR-0024-mufeature-sample-modules.md) | µFeature 샘플은 피처마다 Interface·Impl·Testing·Tests를 나누고, Impl은 조립 모듈만 import한다 | 채택 (`TodoCore`·import 범위·자식 대역 위치는 ADR-0049로 대체됨) |
| [0025](ADR-0025-sample-view-contract-state-and-action.md) | 샘플의 뷰 계약은 모두 `render(state)`와 `handle(action)`으로 둔다 | 채택 (TodoModular LoggedIn의 자식 화면 메서드는 ADR-0030으로, `showScreen`/`hideScreen` 유지는 ADR-0048로 대체됨) |
| [0026](ADR-0026-todomodular-web-views-in-react.md) | TodoModular 웹 뷰는 React와 TypeScript로 쓰고, 프레임워크는 JS 쪽에만 둔다 | 채택 (피처 뷰의 파일 배치는 ADR-0027로 대체됨) |
| [0027](ADR-0027-pure-view-and-adapter.md) | 샘플의 플랫폼 뷰를 순수 뷰와 어댑터로 나눈다 | 채택 |
| [0028](ADR-0028-sample-boundary-check-script.md) | 샘플의 모듈 경계는 import 문을 읽는 스크립트로 검사한다 | 채택 |
| [0029](ADR-0029-new-rib-feature-template.md) | `new-rib`에 µFeature 피처 모드를 두고, 템플릿을 ViewState/ViewAction과 순수 뷰·어댑터 모양으로 바꾼다 | 채택 |
| [0030](ADR-0030-detail-navigation-by-intent.md) | 상세 화면 전환은 뷰 계약에 의도 이름으로 두고, 사용자가 제스처로 닫은 것은 `ViewAction`으로 알린다 | 채택 |
| [0031](ADR-0031-new-rib-platform-connection-templates.md) | 플랫폼 연결 코드는 빌드 때 생성하지 않고 `new-rib` 템플릿으로 한 번 만든다 | 채택 (템플릿 내용과 옵션은 ADR-0045로 대체됨) |
| [0032](ADR-0032-sample-data-layer-with-foundation-essentials.md) | 샘플의 데이터 계층은 공유 모듈 `TodoData`에 두고, 이 모듈에만 FoundationEssentials를 허용한다 | 채택 (Web의 `?todoFailures=`와 "실제 전송 구현은 없다"는 ADR-0033으로, Foundation 허용 범위·데이터 계층 구성은 ADR-0049로 대체됨) |
| [0033](ADR-0033-platform-http-transports.md) | 전송 계층은 플랫폼의 HTTP 스택으로 구현하고, Android는 Kotlin이 보내고 Swift가 결과를 받는다 | 채택 (요청 모델과 Android `start` 인자는 ADR-0034로 넓힘) |
| [0034](ADR-0034-write-requests-auth-and-problem-details.md) | 쓰기 요청과 인증 헤더는 공유 코드가 만들고, 전송 계층은 메서드·헤더·본문을 그대로 보낸다 | 채택 (401 경로와 토큰 갱신은 ADR-0036으로 넓힘) |
| [0035](ADR-0035-platform-input-as-view-action.md) | 클립보드·파일 같은 플랫폼 입력은 뷰가 다루고, 결과 하나만 `ViewAction`으로 넘긴다 | 채택 |
| [0036](ADR-0036-unauthorized-path-and-token-refresh.md) | 401은 저장소 오류 `unauthorized`로 피처에 올리고, 토큰 갱신은 `BearerTokenTransport`가 한 번만 한다 | 채택 |
| [0037](ADR-0037-single-json-channel-per-app.md) | Web·Android 호스트와 코어는 앱당 채널 하나로 JSON 메시지를 주고받는다 | 채택 (임시 배치는 ADR-0041로 대체됨) |
| [0038](ADR-0038-wire-v1-value-rules.md) | wire v1 값 규칙: 64비트 정수·Decimal은 문자열, 키 종류별 딕셔너리 모양, 사용자 타입 매핑 | 채택 |
| [0039](ADR-0039-channel-feature-registry-and-dispatchers.md) | 채널 화면은 생성된 피처 코덱으로 만들고, 셸 디스패처도 생성하며, 재진입한 액션은 큐로 순서를 지킨다 | 채택 (결정 3·6은 ADR-0041로 대체됨) |
| [0040](ADR-0040-wire-neutral-type-rules.md) | wire 타입 규칙 보완: `kind` 이름, 중립 타입 이름, 제네릭 특수화 하나, 재귀, 셸 기능 결과 | 채택 |
| [0041](ADR-0041-channel-screen-tree.md) | 채널 화면은 id 트리로 배치하고, 셸은 생성 스토어의 상태 트리 하나로 그린다 | 채택 |
| [0042](ADR-0042-per-repo-wire-spec-and-versions.md) | wire 명세와 픽스처는 레포마다 따로 두고, 버전 번호가 같을 때만 호환을 약속한다 | 채택 |
| [0043](ADR-0043-shell-capabilities-over-channel.md) | 셸 기능은 채널의 request·response로 부르고, 프록시와 셸 처리 인터페이스를 생성한다 | 채택 |
| [0044](ADR-0044-generated-shell-recorders.md) | 셸 기능 기록기를 프로토콜마다 생성해 코어 테스트에서 요청을 확인하고 응답을 넣는다 | 채택 |
| [0045](ADR-0045-new-rib-channel-screen-templates.md) | `new-rib`의 플랫폼 템플릿은 채널 화면과 뷰 팩토리만 만든다 | 채택 (결정 1의 기반 클래스와 결정 2의 support 옵션은 ADR-0047로 대체됨) |
| [0046](ADR-0046-remove-per-screen-bridge-samples.md) | Web·Android Login 샘플과 화면별 브리지 코드를 지우고, Login 샘플은 iOS 직접 호출 예시로만 남긴다 | 채택 |
| [0047](ADR-0047-channel-view-controllable-in-ribschannel.md) | 채널 화면의 기반 클래스와 `ChannelPlacedScreen`을 `RIBsChannel`로 옮긴다 | 채택 |
| [0048](ADR-0048-state-slot-view-contracts.md) | 뷰 계약을 "상태 하나 + 액션 + 타입 있는 슬롯"으로 코어에 두고, 채널 화면을 범용 클래스로 줄인다 | 채택 |
| [0049](ADR-0049-microfeature-clean-architecture-modules.md) | TodoModular를 화면 µFeature와 `Core/{Domain, Data, Infrastructure}/<영역>` 계층 모듈로 나눈다 | 채택 |
