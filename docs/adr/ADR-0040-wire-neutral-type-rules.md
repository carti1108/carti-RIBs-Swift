### ADR-0040 wire 타입 규칙 보완: `kind` 이름, 중립 타입 이름, 제네릭 특수화 하나, 재귀, 셸 기능 결과
- 상태: 채택
- 날짜: 2026-12-02
- 배경:
  - wire v1 값 규칙(ADR-0038)은 Swift 타입에서 wire로 가는 방향만 정했다. Kotlin 코어(carti-RIBs-KMP K3, KMP#14)가 같은 셸 생성물을 쓰려면 Swift 이름이 아닌 언어 중립 이름과 규칙이 필요하다(#55).
  - 스키마 JSON(`--schema-out`)이 `"Int64"`·`"Date"` 같은 Swift 타입 이름을 그대로 썼다.
  - Swift `Int`는 64비트, Kotlin `Int`는 32비트인데 둘 다 "정수 숫자"로 나갔다. Swift가 2^31을 넘는 `Int`를 보내면 Kotlin 디코딩이 실패한다.
  - 사용자 제네릭 타입(`Page<T>`)은 "지원하지 않는 경계 타입" 오류로 거절됐고, 재귀 타입 규칙은 어디에도 없었다.
  - 셸 기능 결과(`response.result`)의 세 형태는 `docs/wire-format.md`에 적혀 있지만 성공 값·오류 값의 모양은 정해지지 않았다. #45가 이 규칙으로 생성기를 만든다.
  - Crux(facet-generate 0.22)를 참고했다. 플랫폼 너비 정수(`isize`)를 64비트로, 제네릭은 타입 인자 하나로만 원래 이름 그대로 생성하고 두 번째 인자 조합은 오류로 처리한다. Crux의 wire는 bincode라 64비트 정수의 JS 정밀도 문제가 없다.
- 결정:
  1. **`kind` 이름**: 연관값 enum과 화면 액션의 `kind`는 Swift case 이름 그대로다. Kotlin 생성물은 하위 타입 이름의 첫 글자를 소문자로 바꾼 값이다. 이름을 따로 지정하는 수단은 두지 않는다. 바꾸려면 case 이름을 바꾼다. 연관값 이름이 `kind`면 판별 필드와 겹치므로 생성 단계에서 오류다.
  2. **중립 타입 이름**: 스키마 JSON과 명세는 아래 이름을 쓴다. 스키마 JSON `version`을 2로 올린다(wire `v`는 그대로 1).

     | 중립 이름 | Swift | wire |
     |---|---|---|
     | `bool` | `Bool` | `true`/`false` |
     | `int8`·`int16`·`int32` | `Int8`·`Int16`·`Int32`, **`Int`** | 정수 숫자 |
     | `uint8`·`uint16`·`uint32` | `UInt8`·`UInt16`·`UInt32` | 정수 숫자 |
     | `int64`·`uint64` | `Int64`·`UInt64` | 10진 문자열 |
     | `float32`·`float64` | `Float`·`Double` | 숫자 |
     | `decimal` | `Decimal` | 10진 문자열 |
     | `string` | `String` | 문자열 |
     | `timestamp-ms` | `Date` | epoch 밀리초 정수 |
     | `bytes` | `Data` | Base64 문자열 |
     | `uuid` | `UUID` | 문자열 |
     | `url` | `URL` | 문자열 |

     raw 값 enum의 `rawType`도 `string`·`int32`로 쓴다.
  3. **Swift `Int`는 `int32`**: wire는 그대로 정수 숫자다. 생성 Swift 코덱은 디코딩 때 32비트 밖의 값을 오류로 던지고, 인코딩 때 32비트 밖의 값은 계약 위반으로 멈춘다(NaN과 같은 처리). 더 큰 값이 필요하면 계약에서 `Int64`를 쓴다.
  4. **제네릭**: 사용자 제네릭 struct·enum은 계약 안에서 타입 인자 조합 하나로만 쓸 수 있다. 생성물은 원래 이름 하나다(`Page<Tag>` → TS·Kotlin·스키마의 `Page`, 필드는 `Tag`로 채운다). Swift 코덱은 `Page<Tag>`를 받는다. 같은 타입을 다른 인자로 또 쓰거나 인자 없이 쓰면 생성 단계에서 오류다. 언어별 제네릭은 만들지 않는다.
  5. **재귀**: 자기 자신을 `[T]`·`T?`·딕셔너리 값·`indirect` case로 가리키는 struct·enum을 지원한다. wire 규칙은 다른 타입과 같다. 깊이 제한은 두지 않는다.
  6. **셸 기능 결과**: `response.result`는 아래 세 case를 가진 연관값 enum의 wire와 같다. 성공 값과 오류 값은 [값 규칙](../wire-format.md#값)을 따른다.

     ```json
     {"kind": "success", "value": <반환 타입의 wire>}
     {"kind": "failure", "error": <선언한 오류 타입의 wire>}
     {"kind": "transport", "message": "설명"}
     ```

     - 반환 타입이 `Void`면 `{"kind": "success"}`로 `value`를 뺀다. 받는 쪽은 그때 `value`가 있어도 무시한다.
     - 오류 타입이 enum이면 화면 액션처럼 연관값이 없어도 늘 `{"kind": …}` 객체다. 오류 case가 나중에 연관값을 얻어도 다른 case의 wire가 바뀌지 않는다.
     - `transport`는 플랫폼이 만든 오류(연결 실패, 입출력 실패, 타임아웃, 호스트 예외)다. `message`만 담고 공통 오류 코드는 두지 않는다. 의미 해석은 코어가 한다.
     - `throws`가 없는 함수의 `failure`, 모르는 `kind`, 디코딩할 수 없는 `value`·`error`는 코어가 `transport` 오류로 바꿔 호출자에게 돌려준다.
  7. 결정 1·3·5·6은 정상 값의 wire를 바꾸지 않으므로 `v`는 1로 둔다. 3은 Kotlin이 이미 읽지 못하던 범위(명세에 "범위를 넘으면 `Int64`"로 적힌 값)를 Swift도 거절하게 한 것이다.
- 고려했던 대안:
  (1) `kind` 이름을 `--type-map`의 case 이름표나 doc 주석(`/// wire: name`)으로 지정: 이름 바꾸기가 필요한 사례가 없다. 매핑 파일과 세 생성기를 모두 고쳐야 하고, 주석이 동작을 바꾸게 된다.
  (2) Swift `Int`를 Crux처럼 `int64`로: 정보 손실은 없지만 wire v1에서 64비트 정수는 문자열이라 모든 `Int` 필드가 문자열이 되고 `v`를 2로 올려야 한다. 샘플·TS 생성물을 모두 바꾼다.
  (3) `int32`로 표기만 바꾸고 Swift 코덱은 64비트를 계속 받기: 변경이 가장 작지만 Swift가 보낸 큰 값을 Kotlin이 못 읽는 틈이 남아 "타입 하나에 wire 하나"가 깨진다.
  (4) 별도 중립 이름 `int`: 안전 범위를 명세 문장으로만 정하게 되고 Kotlin 코어가 어떤 타입으로 받을지 따로 정해야 한다.
  (5) 제네릭을 지원하지 않고 오류만 내기: 가장 단순하지만 `Page<Todo>` 같은 흔한 모양을 계약에서 매번 손으로 풀어야 한다.
  (6) 특수화마다 합성 이름(`PageTag`·`PageTodo`): 여러 인자 조합을 받지만 이름 충돌 규칙이 더 필요하고 Crux와 달라 KMP가 따라 하기 어렵다.
  (7) TS·Kotlin 제네릭으로 생성: Swift·Kotlin 코덱이 원소 코덱을 인자로 받아야 해 생성기 변경이 가장 크다.
  (8) 셸 기능 결과에 `ok: true/false`와 `value`·`error`를 같은 수준에 두기: 전송 오류를 담을 자리가 따로 필요하고, 다른 연관값 enum과 모양이 달라 새 디코딩 규칙이 생긴다.
  (9) 오류 enum을 일반 값 규칙대로(연관값이 없으면 문자열) 보내기: 오류 case 하나에 연관값을 더하면 그 enum 전체가 문자열에서 객체로 바뀐다.
- 결과:
  - 스키마 JSON이 `version: 2`와 중립 이름을 쓴다. 0.3.x 스키마를 읽던 생성기는 이름 표를 바꿔야 한다.
  - 생성 Swift 코덱의 `Int` 인코딩·디코딩이 32비트 범위를 확인한다. 샘플 생성물을 다시 만든다.
  - 테스트용 계약(`Tests/BridgeGenFixtures/Sample`)에 제네릭·재귀·셸 기능 결과 타입을 더했고, `Fixtures/wire`의 액션 픽스처로 Swift·TS·Kotlin이 같은 값을 확인한다. KMP는 같은 픽스처를 받아 K3에서 확인한다.
  - #45는 결정 6으로 셸 기능 프록시와 셸 인터페이스를 생성한다. #51은 결정 2의 이름으로 명세를 중립화한다.
- 관련: ADR-0037, ADR-0038
