### ADR-0044 셸 기능 기록기를 프로토콜마다 생성해 코어 테스트에서 요청을 확인하고 응답을 넣는다
- 상태: 채택
- 날짜: 2026-12-03
- 배경:
  - 셸 기능을 쓰는 코드를 테스트하려면 지금은 프로토콜마다 가짜를 손으로 쓴다. 예를 들어 `FakeHTTPTransport`는 continuation 대기열, 취소 처리, 응답 함수를 직접 갖고 있다. 셸 기능이 늘면 가짜도 하나씩 는다. 또 이 가짜는 취소된 요청이 아니라 대기열 맨 앞 요청을 끝내는 버그가 있다.
  - Crux는 코어 테스트에서 나간 effect를 모으고, 테스트가 그 요청에 응답을 넣는다. 목 라이브러리 없이 "이 입력이면 이 요청이 나가고, 이 응답이면 이 상태가 된다"를 확인한다.
  - 셸 기능은 이미 bridge-gen이 읽는다(ADR-0043). 메서드 시그니처·오류 타입·`ShellCallError`의 `transport`/`cancelled`를 알고 있어 가짜를 생성할 수 있다.
  - uber/RIBs-iOS에는 같은 역할의 도구가 없다.
- 결정:
  1. **생성**: bridge-gen이 `ShellProvided` 프로토콜마다 `<Protocol>Recorder`를 만든다.
     - 기록기는 프로토콜을 직접 구현한다. 그래서 채널을 쓰는 셸(Web·Android)이든 직접 호출하는 셸(iOS·macOS)이든 같은 코어 테스트에 쓴다.
     - 출력은 새 옵션 `--swift-testing-out <file>`이다. 이 파일은 테스트 지원 타깃에 두고, 앱 타깃에는 넣지 않는다.
     - 생성된 타입은 다른 테스트 모듈에서 쓰도록 `public`이다.
  2. **기록기 모양**:
     - 메서드마다 case가 하나인 `enum Call`을 둔다. 각 case에는 인자와 응답 자리 `ShellCallReply<R, E>`가 들어 있다. 예: `.send(request: HTTPRequest, reply: ShellCallReply<HTTPResponse, HTTPTransportError>)`.
     - `calls`는 나간 순서대로 모든 호출을 담는다. `pendingCalls`는 아직 끝나지 않은 호출만 담는다.
     - 테스트는 끝에서 `pendingCalls.isEmpty`로 남은 요청이 없는지 확인한다.
  3. **응답 자리** `ShellCallReply<R, E: ShellCallError>`:
     - `succeed(_:)`, `fail(_:)`, `failTransport(_:)`로 한 번만 응답한다. 끝난 호출에 다시 응답하면 계약 위반이라 `precondition`으로 실패시킨다.
     - 호출한 Task가 취소되면 채널 프록시와 똑같이 그 자리에서 `E.cancelled`를 던지고, 응답 자리는 `wasCancelled`가 된다. 그 뒤에 넣은 응답은 버린다. 이것으로 늦은 응답을 재현한다.
     - 코어에는 타임아웃이 없다(ADR-0043 결정 6). 셸이 시간 제한을 넘겨 보내는 응답은 테스트가 `failTransport("timeout")`으로 재현한다.
  4. **런타임 위치**: `ShellCallReply`는 공용 라이브러리 타깃에 두지 않는다. 생성 파일에 함께 내보낸다. 채널 코덱의 런타임 헬퍼와 같은 방식이다.
  5. **시계는 셸 기능으로 두지 않는다**:
     - `Task.sleep`은 Wasm·Android 런타임에서 그대로 돈다. 채널로 보내면 타이머마다 메시지가 두 개씩 오간다.
     - `Duration`은 wire 값 타입이 아니고, `CancellationError`는 `ShellCallError`가 아니다.
     - 그래서 시간 제어는 지금처럼 주입한 시계 가짜(샘플 `ManualClock`)로 한다. 이슈 #53의 시계 항목은 이 결정으로 대신한다.
  6. **샘플**:
     - `TodoData` 테스트의 `FakeHTTPTransport`를 생성된 `HTTPTransportRecorder`로 바꾼다.
     - 앱 루트 테스트(`TodoAppRootTests`) 하나를 이렇게 쓴다: 로그인 → `GET /todos` 요청 확인 → 응답 주입 → 목록 render. 피처 테스트는 `TodoData`를 import하지 않으므로(ADR-0032 경계 규칙) 예시는 앱 루트에 둔다.
     - 생성 파일은 새 테스트 지원 타깃 `TodoShellTesting`에 둔다.
- 고려했던 대안:
  1. **범용 `ShellCallRecorder` 하나를 프록시의 `call` 자리에 꽂기**: 생성할 코드가 없다. 대신 테스트가 `JSONValue` 인자로 확인해야 하고, 직접 호출하는 iOS 경로에는 쓸 수 없다. 코어 테스트가 wire 인코딩까지 함께 시험하게 되어, 실패했을 때 원인이 흐려진다.
  2. **메서드별 기록 배열(`recorder.send.calls`)**: 확인하는 코드는 짧다. 대신 서로 다른 메서드 사이의 호출 순서를 잃는다.
  3. **기록기를 채널 코덱 파일(`--swift-out`)에 함께 생성하기**: 옵션이 늘지 않는다. 대신 앱 바이너리에 테스트 코드가 들어가고, 채널을 쓰지 않는 iOS는 코덱 파일이 없다.
  4. **런타임을 새 라이브러리 제품 `RIBsShellTesting`으로 두기**: 생성물이 작아진다. 대신 60줄 안팎의 코드 때문에 공개 API·API 덤프·제품이 하나씩 늘고, 생성기와 라이브러리 버전을 맞춰야 한다.
  5. **시계를 셸 기능 `Clock`으로 두기(이슈 원안)**: 기록기 하나로 시간까지 다룬다. 대신 결정 5의 비용이 들고, 오류 타입과 `Duration` 표현을 새로 정해야 한다.
- 결과:
  - 셸 기능을 쓰는 코드의 테스트에서 손으로 쓴 가짜가 사라진다. 셸 기능을 더하면 기록기도 함께 생성된다.
  - bridge-gen 옵션이 하나 는다. 생성 기록기는 스냅숏 테스트로 고정한다.
  - 샘플에 테스트 지원 타깃이 하나 는다.
- 관련: ADR-0032, ADR-0043, #53, #40
