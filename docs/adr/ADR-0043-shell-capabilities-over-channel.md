### ADR-0043 셸 기능은 채널의 request·response로 부르고, 프록시와 셸 처리 인터페이스를 생성한다
- 상태: 채택
- 날짜: 2026-12-03
- 배경:
  - TodoModular의 HTTP 전송은 플랫폼마다 손으로 이었다. Web은 Swift가 JavaScriptKit으로 `fetch`를 부르고(`FetchHTTPTransport`), Android는 swift-java 핸들(`HTTPTransportHandle`·`HTTPTransportBridge`)과 요청 id 표(`AndroidHTTPTransport`)를 따로 둔다. 셸 기능이 늘면 플랫폼마다 이런 통로가 하나씩 는다.
  - wire v1에는 이미 `request`·`response` envelope과 결과 세 case(`success`·`failure`·`transport`, ADR-0040 결정 6)가 있다. 채널은 지금 `response`를 버린다.
  - Crux는 셸 기능 오류를 결과 타입 안의 case로 넘기고, 플랫폼이 만드는 오류는 전송 오류 하나로 둔다(`crux_http`). 해석은 코어가 한다.
  - 같은 언어 셸(iOS·macOS)은 프로토콜을 직접 구현한다(`URLSessionHTTPTransport`). 채널은 다른 언어 셸에만 쓴다.
- 결정:
  1. **표시**: 셸 기능 프로토콜은 `RIBsChannel`의 마커 프로토콜 `ShellProvided`를 채택한다. bridge-gen은 `--core-dir`·피처 Interface에서 이 프로토콜을 읽는다. 조건은 `@MainActor`, 메서드는 `async throws(E) -> R`(`R`은 없어도 된다), 인자와 `R`은 wire 값 타입, `E`는 enum이다. 던지지 않는 메서드는 받지 않는다. 전송 실패와 취소를 돌려줄 자리가 없다.
  2. **오류 타입**: `E`는 `RIBsChannel`의 `ShellCallError`를 따른다. 요구 사항은 `static func transport(_ message: String) -> Self`와 `static var cancelled: Self` 둘이다. 프록시는 `transport` 결과, 디코딩할 수 없는 결과, 모르는 `kind`를 `transport(message)`로, Task 취소를 `cancelled`로 바꿔 던진다. 셸이 보낸 `failure.error`는 `E`로 디코딩해 그대로 던진다. `error`는 연관값이 없어도 늘 `{"kind": …}` 객체다(wire-format.md). 같은 enum을 다른 자리에서 값으로 쓰면 그 자리는 보통 값 규칙을 따른다. 기존 `async throws(HTTPTransportError)` 시그니처가 그대로 남는다.
  3. **Swift 프록시**: bridge-gen이 프로토콜마다 `<Protocol>ChannelProxy`를 생성한다. 호출하면 `request`(`port`=프로토콜 이름, `method`=메서드 이름, `args`=인자 이름을 키로 한 객체)를 보내고 `response`를 기다린다.
  4. **채널**: `Channel.call(port:method:args:)`가 요청 id(`r1`, `r2`…)를 발급하고 대기 중인 호출을 든다. 받은 `response`는 id로 짝을 맞춘다. 모르는 id(취소했거나 이미 끝난 요청)의 응답은 버린다.
  5. **취소**: 호출한 Task가 취소되면 코어는 그 자리에서 `cancelled`로 끝내고 늦게 온 응답은 버린다. 셸에 알리는 메시지(`cancel` op)는 두지 않는다. wire `v`는 1 그대로다.
  6. **타임아웃**: 코어는 타이머를 두지 않는다. 시간 제한은 셸의 플랫폼 스택(`fetch`, `HttpURLConnection`)이 정하고 넘으면 `transport`로 답한다.
  7. **셸 생성물**: TS·Kotlin에 셸 기능마다 처리 인터페이스를 만든다. TS는 `Promise<ShellResult<R, E>>`를 돌려주고, Kotlin은 결과 콜백 `(ShellResult<R, E>) -> Unit`을 받는다(코루틴 의존 없음). 생성 스토어가 `request`를 받아 처리 인터페이스를 부르고 `response`를 보낸다. 처리 중 던진 예외와 등록되지 않은 셸 기능은 `transport`로 답한다.
  8. **샘플**: TodoModular Web의 `FetchHTTPTransport`와 Android의 `AndroidHTTPTransport`·`HTTPTransportHandle`·`HTTPTransportBridge`를 지우고, TS `fetch` 처리와 Kotlin `HttpURLConnection` 처리를 생성 인터페이스로 구현한다. iOS는 `URLSessionHTTPTransport`를 그대로 쓴다.
- 고려했던 대안:
  (1) `cancel` op를 더하고 wire `v`를 2로 올리기: 셸이 진행 중인 HTTP를 끊을 수 있다. 대신 받는 쪽이 모르는 `op`를 오류로 보므로 번호를 올려야 하고(ADR-0042), carti-RIBs-KMP도 같이 따라와야 한다. 끊지 못해도 결과를 버리면 코어 동작은 같고, 쓰기 요청은 끊어도 서버에 닿았을 수 있어 코어가 결과를 모르는 점은 같다.
  (2) 코어 타임아웃: 응답이 영영 오지 않는 셸 버그를 막는다. 대신 채널에 시계를 넣어야 하고(#53의 `Clock` 셸 기능 이후), 플랫폼 스택의 시간 제한과 둘이 된다.
  (3) 오류 타입의 case 이름 규칙(`transport(String)`·`cancelled` case가 있어야 함): 프로토콜 없이 된다. 대신 규칙이 코드에 드러나지 않고, `HTTPTransportError.unreachable`처럼 이미 있는 case 이름을 바꿔야 한다.
  (4) 프록시가 `throws(ShellCallFailure<E>)`로 감싸 던지기: 오류 타입에 요구 사항이 없다. 대신 기존 셸 기능 시그니처와 호출부가 모두 바뀐다.
  (5) Kotlin 처리 인터페이스를 `suspend fun`으로: 코드가 짧다. 대신 샘플과 생성물이 kotlinx.coroutines에 묶인다.
- 결과:
  - `RIBsChannel` 공개 API가 는다: `ShellProvided`, `ShellCallError`, `Channel.call`. `TodoData`가 `RIBsChannel`을 가져온다.
  - 셸 기능을 더할 때 플랫폼별 브리지 코드를 쓰지 않는다. 셸은 생성 인터페이스만 구현한다.
  - 코어가 취소해도 셸의 요청은 끝까지 간다. 늦은 응답은 버려진다.
  - 응답이 오지 않으면 호출은 Task가 취소될 때까지 기다린다.
- 관련: ADR-0033, ADR-0037, ADR-0040, ADR-0042, #45, #53
