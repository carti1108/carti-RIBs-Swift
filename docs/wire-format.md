# 채널 wire format v1

셸(Web·Android 등 코어와 다른 언어로 쓴 부분)과 공유 코어가 주고받는 메시지 형식이다. 코어 언어는 정하지 않는다. 결정의 이유는 [ADR-0037](adr/ADR-0037-single-json-channel-per-app.md)(채널), [ADR-0038](adr/ADR-0038-wire-v1-value-rules.md)(값 규칙), [ADR-0040](adr/ADR-0040-wire-neutral-type-rules.md)(중립 이름·제네릭·재귀·셸 기능 결과)에 있다. 이 레포의 구현은 `Sources/RIBsChannel`과 bridge-gen 생성 코덱이고, Swift·TS·Kotlin 테스트가 같은 픽스처([Fixtures/wire](../Fixtures/wire/README.md))로 이 형식을 확인한다.

이 명세와 픽스처는 이 레포의 것이다. Kotlin 코어인 carti-RIBs-KMP는 자기 명세([wire-contract.md](https://github.com/carti1108/carti-RIBs-KMP/blob/main/docs/wire-contract.md))와 픽스처를 가진다. 두 구현은 wire `v`와 스키마 `version`이 같을 때만 서로 호환을 약속한다([버전 규칙](#버전-규칙), ADR-0042).

## 채널

- 앱당 채널 하나. 셸은 두 함수만 구현한다.
  - 코어 → 셸: `send(message: String)`
  - 셸 → 코어: `receive(message: String)`
- 메시지 하나는 UTF-8 JSON 객체 하나다.
- 한 방향의 메시지는 보낸 순서대로 도착해야 한다. 두 방향 사이의 순서는 보장하지 않는다.
- 코어는 메시지를 메인 액터에서 처리한다. 셸은 `receive`를 UI 스레드(Web은 유일한 스레드, Android는 메인 루퍼)에서 부른다. 생성 Kotlin 스토어는 `onMain`으로 넘긴다.
- 셸은 `send` 처리 중에 `receive`를 불러도 된다(재진입). 코어는 그 액션의 형식을 바로 검사하고, 전달은 진행 중인 작업이 끝난 뒤 들어온 순서대로 한다(ADR-0039).

## envelope

모든 메시지는 `v`와 `op`를 가진다.

| 필드 | 타입 | 설명 |
|---|---|---|
| `v` | 숫자 | 형식 버전. 지금은 `1` |
| `op` | 문자열 | 아래 여섯 가지 중 하나 |

### 코어 → 셸

| `op` | 필드 | 뜻 |
|---|---|---|
| `mount` | `screenId`, `feature`, `parentId`?, `slot`? | 화면 하나가 생겼다. `feature`는 계약(피처) 이름(예: `LoggedOut`). 자식 화면이면 부모 id와 슬롯 이름이 붙는다 |
| `render` | `screenId`, `state` | 그 화면의 상태 전체 스냅숏 |
| `unmount` | `screenId` | 화면이 없어졌다. 이후 그 id의 `action`은 버린다 |
| `request` | `requestId`, `port`, `method`, `args` | 셸 기능 호출. `port`는 셸 기능 이름, `method`는 함수 이름이다. `args`는 인자 이름을 키로 한 객체. 필드 이름 `port`는 v1 그대로 둔다 |

### 셸 → 코어

| `op` | 필드 | 뜻 |
|---|---|---|
| `action` | `screenId`, `action` | 사용자의 액션 |
| `response` | `requestId`, `result` | `request`의 결과 |

`screenId`·`requestId`는 코어가 정하는 문자열이다. 셸은 값의 형식을 해석하지 않는다.

`result`는 셋 중 하나다. 아래 세 case를 가진 연관값 enum의 wire와 같다.

```json
{"kind": "success", "value": …}
{"kind": "failure", "error": {"kind": …}}
{"kind": "transport", "message": "설명"}
```

- `value`는 반환 타입의 wire다. 반환 타입이 `Void`면 `{"kind": "success"}`로 `value`를 뺀다. 받는 쪽은 그때 `value`가 있어도 무시한다.
- `error`는 셸 기능 함수가 선언한 오류 타입의 wire다. 오류 타입이 enum이면 화면 액션처럼 연관값이 없어도 늘 `{"kind": …}` 객체다.
- 플랫폼이 만드는 오류(연결 실패, 입출력 실패, 타임아웃, 셸 예외)는 모두 `transport`다. `message`만 담고 공통 오류 코드는 두지 않는다.
- `throws`가 없는 함수의 `failure`, 모르는 `kind`, 디코딩할 수 없는 `value`·`error`는 코어가 `transport` 오류로 바꿔 호출자에게 돌려준다.

### 예

```json
{"v":1,"op":"mount","screenId":"1","feature":"LoggedOut"}
{"v":1,"op":"render","screenId":"1","state":{"errorMessage":null,"isLoading":false}}
{"v":1,"op":"action","screenId":"1","action":{"kind":"loginTapped","rawName":"kim"}}
{"v":1,"op":"unmount","screenId":"1"}
```

## 셸 기능 호출

코어가 셸의 기능(HTTP 전송 등)을 `request`로 부르고 셸이 `response`로 답한다(ADR-0043). 셸 기능은 스키마 JSON의 `shellCapabilities`에 적힌다.

- 코어는 요청마다 새 `requestId`를 쓴다. 셸은 받은 `requestId`를 그대로 돌려준다.
- 셸은 `request` 하나에 `response`를 하나만 보낸다. 처리할 셸 기능·함수가 없거나 처리 중 예외가 나면 `transport`로 답한다.
- 코어는 호출을 취소하면 그 자리에서 끝내고, 나중에 온 그 id의 `response`와 모르는 id의 `response`를 버린다. 셸에 취소를 알리는 메시지는 없다.
- 코어는 시간 제한을 두지 않는다. 셸이 플랫폼의 시간 제한을 넘기면 `transport`로 답한다.
- `request`는 화면 트리를 바꾸지 않는다.

```json
{"v":1,"op":"request","requestId":"r1","port":"HTTPTransport","method":"send","args":{"request":{"method":"GET","path":"/todos","headers":{},"body":null}}}
{"v":1,"op":"response","requestId":"r1","result":{"kind":"success","value":{"status":200,"body":[91,93]}}}
{"v":1,"op":"response","requestId":"r2","result":{"kind":"failure","error":{"kind":"unreachable"}}}
```

코어 테스트는 wire를 거치지 않고 `bridge-gen --swift-testing-out`이 만든 `<셸 기능>Recorder`를 넣는다(ADR-0044). 기록기는 나간 호출을 `calls`에 모으고, 테스트가 각 호출의 `reply`에 `succeed`·`fail`·`failTransport`로 답한다. 취소와 늦은 응답은 위 규칙과 같게 처리한다.

## 화면 수명

- 코어는 화면이 활성이고 배치됐을 때 `mount`, 둘 중 하나가 풀리면 `unmount`를 보낸다. 셸은 첫 `render`를 받기 전까지 그 화면을 그리지 않는다.
- 같은 `screenId`가 `unmount` 뒤에 다시 `mount`될 수 있다. 셸은 새 화면처럼 다룬다. 코어는 다시 올린 화면의 마지막 상태를 `mount` 바로 뒤에 `render`로 보낸다.
- `mount` 전이나 `unmount` 뒤에 온 그 id의 `action`은 코어가 버린다.
- 코어는 `action` 하나를 처리하는 동안 생긴 `render`를 화면마다 마지막 상태 하나로 합쳐, 그 처리가 끝날 때 처음 render한 화면 순서대로 보낸다. 그사이 `mount`·`unmount`는 바로 보내므로 합친 `render`는 그 화면의 `mount` 뒤에 온다. 처리 중 내려간 화면의 대기 `render`는 보내지 않는다. 액션 처리 밖(비동기 작업 완료 등)에서 생긴 `render`는 바로 보낸다. 같은 언어 셸(iOS·macOS)은 채널을 쓰지 않으므로 이 규칙과 관계없다.

### 화면 트리

화면은 id 트리를 이룬다(ADR-0041). `parentId`가 없는 화면은 맨 위 화면이고, 있으면 부모의 `slot` 자리에 놓인다.

- 슬롯 이름은 부모 계약이 선언한다. 스키마의 `features[].slots`에 있다. Swift 코어는 부모 피처 Interface의 `enum <Feature>Slot` case(raw 값이 String이면 그 값)를 bridge-gen이 읽는다. 선언하지 않은 슬롯으로 온 `mount`는 오류다.
- 자식의 `mount`는 언제나 부모의 `mount` 뒤에 온다. 부모가 아직 올라가지 않았으면 코어가 기다렸다가, 부모를 올린 뒤 기다리던 자식을 만든 순서대로 올린다.
- 부모가 내려가면 코어는 자식부터 깊은 순서로 `unmount`를 보낸다. 셸은 부모의 `unmount`만 받아도 그 아래 화면을 모두 지운다.
- 화면이 다른 부모나 슬롯으로 옮기면 `unmount` 뒤 새 자리로 `mount`가 온다.
- 슬롯 하나에는 화면 하나가 놓인다. 화면을 그 자리에 둘지, 형제 슬롯과 함께 어떻게 보일지(상세가 목록을 가리는지 등)는 셸의 부모 뷰가 정한다.
- 생성 스토어(TS `createChannelStore`, Kotlin `ChannelStore`)가 이 트리와 화면별 상태를 든다. 부모 화면의 `slots`에 슬롯별 자식 id가 있다.

## 값

`state`·`action`·`args`·`result` 안의 값은 중립 wire 타입을 따른다. 원칙은 타입 하나에 정보를 잃지 않는 wire 형태 하나다. 중립 이름은 스키마 JSON([형식](schema-json.md))이 쓰는 이름이고, 코어 언어가 무엇이든 이 이름으로 타입을 맞춘다.

- **Swift 코어**: 이 레포의 bridge-gen이 계약 타입에서 코덱을 만든다.
- **Kotlin 코어**: carti-RIBs-KMP의 대응이다(KMP ADR-0020). 이 레포는 그 동작을 보증하지 않는다.
- **TS 셸·Kotlin 셸**: 이 레포의 bridge-gen이 만드는 셸 생성물이다.

| 중립 이름 | wire | Swift 코어 | Kotlin 코어 | TS 셸 | Kotlin 셸 |
|---|---|---|---|---|---|
| `bool` | `true`/`false` | `Bool` | `Boolean` | `boolean` | `Boolean` |
| `int8`·`int16`·`int32` | 정수 숫자 | `Int8`·`Int16`·`Int32`, `Int` | `Byte`·`Short`·`Int` | `number` | `Byte`·`Short`·`Int` |
| `uint8`·`uint16`·`uint32` | 정수 숫자 | `UInt8`·`UInt16`·`UInt32` | `UByte`·`UShort`·`UInt` | `number` | `UByte`·`UShort`·`UInt` |
| `int64`·`uint64` | 10진 문자열 | `Int64`·`UInt64` | `Long`·`ULong` | 브랜드 문자열 `Int64`·`UInt64` | `Long`·`ULong` |
| `float32`·`float64` | 숫자 | `Float`·`Double` | `Float`·`Double` | `number` | `Float`·`Double` |
| `decimal` | 문자열(`-?[0-9]+(\.[0-9]+)?`) | `Decimal` | `WireDecimal` | `string` | `java.math.BigDecimal` |
| `string` | 문자열 | `String` | `String` | `string` | `String` |
| `url`, `uuid` | 문자열(`absoluteString`, `uuidString`) | `URL`, `UUID` | `String`(`WireUrl`·`WireUuid` 표시) | `string` | `String` |
| `timestamp-ms` | epoch 밀리초 정수 | `Date` | `Long`(`WireEpochMillis` 표시) | `number` | `Long` |
| `bytes` | Base64 문자열 | `Data` | `String`(`WireBytes` 표시) | `string` | `String` |
| optional | 값 또는 `null`. 필드는 없어도 `null`로 본다 | `Optional` | nullable | `T \| null` | `T?` |
| array, set | 배열. set은 원소가 순서를 가지면 정렬 | `Array`, `Set` | `List`, `Set` | `T[]` | `List`, `Set` |
| dictionary(문자열 키) | 객체 | `[String: V]` | `Map<String, V>` | `Record<string, V>` | `Map<String, V>` |
| dictionary(문자열 raw 값 enum 키) | 객체(키는 raw 값) | `[E: V]` | `Map<E, V>` | `Partial<Record<E, V>>` | `Map<E, V>` |
| dictionary(그 밖의 키) | `[{"key": k, "value": v}]`. 키가 순서를 가지면 정렬 | `[K: V]` | `Map<K, V>` | `{ key: K; value: V }[]` | `Map<K, V>` |
| struct | 프로퍼티 이름을 키로 한 객체 | struct | `data class` | 객체 타입 | `data class` |
| raw 값 enum | raw 값 | raw 값을 명시한 enum | `enum class`(`@WireRawString`·`@WireRawInt`) | 리터럴 유니언 | `enum class`(`rawValue`) |
| 연관값 없는 enum | case 이름 문자열 | enum | `enum class` | 리터럴 유니언 | `enum class` |
| 판별 유니언 | `{"kind": "case 이름", 필드: 값, …}` | 연관값 enum. 이름 없는 연관값은 `value`(하나)·`arg0`… | sealed | 판별 유니언 | `sealed interface` |
| 제네릭 | 인자를 채운 struct·enum과 같다 | `Page<Tag>` | `Page<Tag>` | `Page`(인자를 채운 필드) | `Page`(인자를 채운 필드) |
| 사용자 매핑 | 정한 기본형(`string`·`number`·`bool`) | `--type-map` | 기본형 kind의 `KSerializer` | 정한 타입, 없으면 wire 타입 | 정한 타입과 변환 식, 없으면 wire 타입 |

- 화면 액션(`<Feature>ViewAction`)은 연관값이 없어도 늘 `{"kind": …}` 객체다.
- `kind`는 case 이름이다. Swift는 case 이름 그대로, Kotlin(코어·셸 생성물)은 하위 타입 이름의 첫 글자를 소문자로 바꾼 값이다. 따로 지정하는 수단은 없다. 필드 이름이 `kind`면 생성 단계에서 오류다.
- 튜플·클로저·프로토콜 타입은 생성 단계에서 오류다. 튜플은 struct로 바꾼다.
- Swift 코어: `Int`는 `int32`다. 생성 Swift 코덱은 32비트 밖의 값을 디코딩 오류로 던지고, 인코딩하면 계약 위반으로 멈춘다. 더 큰 값은 `Int64`를 쓴다.
- 제네릭 struct·enum은 계약 안에서 타입 인자 조합 하나로만 쓴다. 생성물 이름은 원래 이름 하나라 다른 인자로 또 쓰거나 인자 없이 쓰면 생성 단계에서 오류다.
- 자기 자신을 `[T]`·`T?`·딕셔너리 값·`indirect` case로 가리키는 재귀 타입은 다른 타입과 같은 규칙으로 보낸다.
- `Double`·`Float`의 NaN·무한대는 JSON에 쓸 수 없다. 인코딩하면 계약 위반으로 멈춘다.

### 디코딩 오류

받은 값이 코어 타입에 정보를 잃지 않고 들어가지 않으면 디코딩이 실패한다.

- 정수 자리에 소수(`1.5`)나 범위 밖 값(`int32`는 32비트 범위), 숫자로 온 `int64`, 범위 밖 10진 문자열
- 문법에 맞지 않는 `Decimal`(`12abc`), 잘못된 Base64·UUID·URL
- 모르는 enum 값·`kind`, 빠진 필드, 같은 키가 두 번 든 `[{key, value}]`

TS 생성물은 타입 선언뿐이라 검사하지 않는다. Kotlin은 `UUID`·`URL`·`Data`를 문자열로 두므로 그 형식은 검사하지 않는다.

### 사용자 타입 매핑 (`--type-map`)

Swift 코어 bridge-gen 옵션이다. 계약에 있는 Swift 타입의 wire 형태와 언어별 타입을 JSON 파일로 정한다. 같은 이름의 선언보다 우선한다.

```json
{
  "types": {
    "Money": {
      "wire": "string",
      "swift": { "encode": "$0.text", "decode": "Money(text: $0)" },
      "ts": "string",
      "kotlin": { "type": "java.math.BigDecimal", "encode": "$0.toPlainString()", "decode": "java.math.BigDecimal($0)" }
    }
  }
}
```

- `$0`은 값 자리다. `swift.encode`는 Swift 값 → wire 값(`String`·`Double`·`Bool`), `swift.decode`는 wire 값 → Swift 값 또는 nil(nil이면 디코딩 오류)이다.
- `ts`·`kotlin`은 선택이다. 없으면 wire 타입(`string`·`number`·`boolean`, `String`·`Double`·`Boolean`)을 그대로 쓴다.

## 버전 규칙

번호는 둘이다. 메시지 형식은 envelope의 `v`(지금 `1`), 스키마 JSON 형식은 `version`(지금 `3`)이다. 두 구현(Swift 코어, Kotlin 코어, 셸 생성물)은 번호가 같을 때만 서로 읽을 수 있다고 약속한다(ADR-0042).

- 받는 쪽은 `v`가 자기가 아는 버전이 아니면 그 메시지를 오류로 처리한다. 스키마 입력(`--schema-in`)도 모르는 `version`은 오류다.
- 같은 번호 안에서는 선택 필드를 더할 수만 있다. 받는 쪽은 모르는 필드를 무시한다.
- 선택 필드(`parentId`, `slot`)는 값이 없으면 빼서 보낸다. 받는 쪽은 `null`도 없는 것으로 본다.
- 필드를 지우거나 이름·타입·뜻을 바꾸거나 필수 필드를 더하면 번호를 올린다. `op`를 지울 때도 `v`를 올린다.
- 모르는 `op`는 오류다.
- 먼저 바꾸는 레포가 번호를 올리고, 이 절의 변경 기록에 적고, 다른 레포에 이슈를 연다. 다른 레포가 따라오기 전까지 그 번호에서는 호환되지 않는다.

### 변경 기록

| 번호 | 바뀐 점 |
|---|---|
| wire `v` 1 | 처음 형식(ADR-0037, ADR-0038) |
| 스키마 `version` 2 | 타입 이름을 중립 이름으로(ADR-0040) |
| 스키마 `version` 3 | `features[].hasChildSlots`(bool) 대신 `features[].slots`(슬롯 이름 배열)(ADR-0041, ADR-0042) |
