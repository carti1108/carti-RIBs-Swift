# 채널 wire format v1

Web·Android 호스트와 공유 Swift 코어가 주고받는 메시지 형식이다. 결정의 이유는 [ADR-0037](adr/ADR-0037-single-json-channel-per-app.md)(채널), [ADR-0038](adr/ADR-0038-wire-v1-value-rules.md)(값 규칙), [ADR-0040](adr/ADR-0040-wire-neutral-type-rules.md)(중립 이름·제네릭·재귀·셸 기능 결과)에 있다. Swift 구현은 `Sources/RIBsChannel`과 bridge-gen 생성 코덱이다. 세 언어가 같은 픽스처([Fixtures/wire](../Fixtures/wire/README.md))로 이 형식을 확인한다.

## 채널

- 앱당 채널 하나. 호스트는 두 함수만 구현한다.
  - 코어 → 호스트: `send(message: String)`
  - 호스트 → 코어: `receive(message: String)`
- 메시지 하나는 UTF-8 JSON 객체 하나다.
- 한 방향의 메시지는 보낸 순서대로 도착해야 한다. 두 방향 사이의 순서는 보장하지 않는다.
- 코어는 메시지를 메인 액터에서 처리한다. 호스트는 `receive`를 UI 스레드(Web은 유일한 스레드, Android는 메인 루퍼)에서 부른다. 생성 Kotlin 스토어는 `onMain`으로 넘긴다.
- 호스트는 `send` 처리 중에 `receive`를 불러도 된다(재진입). 코어는 그 액션의 형식을 바로 검사하고, 전달은 진행 중인 작업이 끝난 뒤 들어온 순서대로 한다(ADR-0039).

## envelope

모든 메시지는 `v`와 `op`를 가진다.

| 필드 | 타입 | 설명 |
|---|---|---|
| `v` | 숫자 | 형식 버전. 지금은 `1` |
| `op` | 문자열 | 아래 여섯 가지 중 하나 |

### 코어 → 호스트

| `op` | 필드 | 뜻 |
|---|---|---|
| `mount` | `screenId`, `feature`, `parentId`?, `slot`? | 화면 하나가 생겼다. `feature`는 Swift 피처 이름(예: `LoggedOut`). 자식 화면이면 부모 id와 슬롯 이름이 붙는다 |
| `render` | `screenId`, `state` | 그 화면의 상태 전체 스냅숏 |
| `unmount` | `screenId` | 화면이 없어졌다. 이후 그 id의 `action`은 버린다 |
| `request` | `requestId`, `port`, `method`, `args` | 포트 호출. `args`는 인자 이름을 키로 한 객체 |

### 호스트 → 코어

| `op` | 필드 | 뜻 |
|---|---|---|
| `action` | `screenId`, `action` | 사용자의 액션 |
| `response` | `requestId`, `result` | `request`의 결과 |

`screenId`·`requestId`는 코어가 정하는 문자열이다. 호스트는 값의 형식을 해석하지 않는다.

`result`는 셋 중 하나다(포트 프록시는 #45에서 만든다). 아래 세 case를 가진 연관값 enum의 wire와 같다.

```json
{"kind": "success", "value": …}
{"kind": "failure", "error": {"kind": …}}
{"kind": "transport", "message": "설명"}
```

- `value`는 반환 타입의 wire다. 반환 타입이 `Void`면 `{"kind": "success"}`로 `value`를 뺀다. 받는 쪽은 그때 `value`가 있어도 무시한다.
- `error`는 포트 함수가 선언한 오류 타입의 wire다. 오류 타입이 enum이면 화면 액션처럼 연관값이 없어도 늘 `{"kind": …}` 객체다.
- 플랫폼이 만드는 오류(연결 실패, 입출력 실패, 타임아웃, 호스트 예외)는 모두 `transport`다. `message`만 담고 공통 오류 코드는 두지 않는다.
- `throws`가 없는 함수의 `failure`, 모르는 `kind`, 디코딩할 수 없는 `value`·`error`는 코어가 `transport` 오류로 바꿔 호출자에게 돌려준다.

### 예

```json
{"v":1,"op":"mount","screenId":"1","feature":"LoggedOut"}
{"v":1,"op":"render","screenId":"1","state":{"errorMessage":null,"isLoading":false}}
{"v":1,"op":"action","screenId":"1","action":{"kind":"loginTapped","rawName":"kim"}}
{"v":1,"op":"unmount","screenId":"1"}
```

## 화면 수명

- 코어는 화면이 활성이고 배치됐을 때 `mount`, 둘 중 하나가 풀리면 `unmount`를 보낸다. 호스트는 첫 `render`를 받기 전까지 그 화면을 그리지 않는다.
- 같은 `screenId`가 `unmount` 뒤에 다시 `mount`될 수 있다. 호스트는 새 화면처럼 다룬다. 코어는 다시 올린 화면의 마지막 상태를 `mount` 바로 뒤에 `render`로 보낸다.
- `mount` 전이나 `unmount` 뒤에 온 그 id의 `action`은 코어가 버린다.
- 코어는 `action` 하나를 처리하는 동안 생긴 `render`를 화면마다 마지막 상태 하나로 합쳐, 그 처리가 끝날 때 처음 render한 화면 순서대로 보낸다. 그사이 `mount`·`unmount`는 바로 보내므로 합친 `render`는 그 화면의 `mount` 뒤에 온다. 처리 중 내려간 화면의 대기 `render`는 보내지 않는다. 액션 처리 밖(비동기 작업 완료 등)에서 생긴 `render`는 바로 보낸다. 같은 언어 셸(iOS·macOS)은 채널을 쓰지 않으므로 이 규칙과 관계없다.

### 화면 트리

화면은 id 트리를 이룬다(ADR-0041). `parentId`가 없는 화면은 맨 위 화면이고, 있으면 부모의 `slot` 자리에 놓인다.

- 슬롯 이름은 부모 피처 Interface의 `enum <Feature>Slot` case다(raw 값이 String이면 그 값). bridge-gen이 스키마의 `slots`로 내보낸다. 선언하지 않은 슬롯으로 온 `mount`는 오류다.
- 자식의 `mount`는 언제나 부모의 `mount` 뒤에 온다. 부모가 아직 올라가지 않았으면 코어가 기다렸다가, 부모를 올린 뒤 기다리던 자식을 만든 순서대로 올린다.
- 부모가 내려가면 코어는 자식부터 깊은 순서로 `unmount`를 보낸다. 호스트는 부모의 `unmount`만 받아도 그 아래 화면을 모두 지운다.
- 화면이 다른 부모나 슬롯으로 옮기면 `unmount` 뒤 새 자리로 `mount`가 온다.
- 슬롯 하나에는 화면 하나가 놓인다. 화면을 그 자리에 둘지, 형제 슬롯과 함께 어떻게 보일지(상세가 목록을 가리는지 등)는 호스트의 부모 뷰가 정한다.
- 생성 스토어(TS `createChannelStore`, Kotlin `ChannelStore`)가 이 트리와 화면별 상태를 든다. 부모 화면의 `slots`에 슬롯별 자식 id가 있다.

## 값

`state`·`action`·`args`·`result` 안의 값은 bridge-gen이 Swift 타입에서 만든 형식을 따른다. 원칙은 타입 하나에 정보를 잃지 않는 wire 형태 하나다. 언어별 타입은 생성기가 정한다. 중립 이름은 스키마 JSON(`--schema-out`)이 쓰는 이름이고, 다른 언어의 코어도 이 이름으로 타입을 맞춘다.

| 중립 이름 | Swift | wire | TS | Kotlin |
|---|---|---|---|---|
| `bool` | `Bool` | `true`/`false` | `boolean` | `Boolean` |
| `int8`·`int16`·`int32` | `Int8`·`Int16`·`Int32`, `Int` | 정수 숫자 | `number` | `Byte`·`Short`·`Int` |
| `uint8`·`uint16`·`uint32` | `UInt8`·`UInt16`·`UInt32` | 정수 숫자 | `number` | `UByte`·`UShort`·`UInt` |
| `int64`·`uint64` | `Int64`·`UInt64` | 10진 문자열 | 브랜드 문자열 `Int64`·`UInt64` | `Long`, `ULong` |
| `float32`·`float64` | `Float`·`Double` | 숫자 | `number` | `Float`, `Double` |
| `decimal` | `Decimal` | 문자열(`-?[0-9]+(\.[0-9]+)?`) | `string` | `java.math.BigDecimal` |
| `string` | `String` | 문자열 | `string` | `String` |
| `url`, `uuid` | `URL`, `UUID` | 문자열(`absoluteString`, `uuidString`) | `string` | `String` |
| `timestamp-ms` | `Date` | epoch 밀리초 정수 | `number` | `Long` |
| `bytes` | `Data` | Base64 문자열 | `string` | `String` |
| — | `Optional` | 값 또는 `null`. 필드는 없어도 `null`로 본다 | `T \| null` | `T?` |
| — | `Array`, `Set` | 배열. `Set`은 원소가 순서를 가지면 정렬 | `T[]` | `List`, `Set` |
| — | `[String: V]` | 객체 | `Record<string, V>` | `Map<String, V>` |
| — | `[E: V]`, `E`는 String raw 값 enum | 객체(키는 raw 값) | `Partial<Record<E, V>>` | `Map<E, V>` |
| — | 그 밖의 키 `[K: V]` | `[{"key": k, "value": v}]`. 키가 순서를 가지면 정렬 | `{ key: K; value: V }[]` | `Map<K, V>` |
| — | struct | 프로퍼티 이름을 키로 한 객체 | 객체 타입 | `data class` |
| — | raw 값을 명시한 enum | raw 값 | 리터럴 유니언 | `enum class`(`rawValue`) |
| — | 연관값 없는 enum | case 이름 문자열 | 리터럴 유니언 | `enum class` |
| — | 연관값 enum | `{"kind": "case 이름", 연관값 이름: 값, …}`. 이름 없는 연관값은 `value`(하나)·`arg0`… | 판별 유니언 | `sealed interface` |
| — | 제네릭 struct·enum(`Page<Tag>`) | 인자를 채운 struct·enum과 같다 | `Page`(인자를 채운 필드) | `Page`(인자를 채운 필드) |
| — | `--type-map`으로 정한 타입 | 정한 기본형(`string`·`number`·`bool`) | 정한 타입, 없으면 wire 타입 | 정한 타입과 변환 식, 없으면 wire 타입 |

- 화면 액션(`<Feature>ViewAction`)은 연관값이 없어도 늘 `{"kind": …}` 객체다.
- `kind`는 Swift case 이름 그대로다(Kotlin 생성물은 하위 타입 이름의 첫 글자를 소문자로 바꾼 값). 따로 지정하는 수단은 없다. 연관값 이름이 `kind`면 생성 단계에서 오류다.
- 튜플·클로저·프로토콜 타입은 생성 단계에서 오류다. 튜플은 struct로 바꾼다.
- Swift `Int`는 `int32`다. 생성 Swift 코덱은 32비트 밖의 값을 디코딩 오류로 던지고, 인코딩하면 계약 위반으로 멈춘다. 더 큰 값은 `Int64`를 쓴다.
- 제네릭 struct·enum은 계약 안에서 타입 인자 조합 하나로만 쓴다. 생성물 이름은 원래 이름 하나라 다른 인자로 또 쓰거나 인자 없이 쓰면 생성 단계에서 오류다.
- 자기 자신을 `[T]`·`T?`·딕셔너리 값·`indirect` case로 가리키는 재귀 타입은 다른 타입과 같은 규칙으로 보낸다.
- `Double`·`Float`의 NaN·무한대는 JSON에 쓸 수 없다. 인코딩하면 계약 위반으로 멈춘다.

### 디코딩 오류

받은 값이 Swift 타입에 정보를 잃지 않고 들어가지 않으면 디코딩이 실패한다.

- 정수 자리에 소수(`1.5`)나 범위 밖 값(Swift `Int`는 32비트 범위), 숫자로 온 `Int64`, 범위 밖 10진 문자열
- 문법에 맞지 않는 `Decimal`(`12abc`), 잘못된 Base64·UUID·URL
- 모르는 enum 값·`kind`, 빠진 필드, 같은 키가 두 번 든 `[{key, value}]`

TS 생성물은 타입 선언뿐이라 검사하지 않는다. Kotlin은 `UUID`·`URL`·`Data`를 문자열로 두므로 그 형식은 검사하지 않는다.

### 사용자 타입 매핑 (`--type-map`)

계약에 있는 Swift 타입의 wire 형태와 언어별 타입을 JSON 파일로 정한다. 같은 이름의 선언보다 우선한다.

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

- 받는 쪽은 `v`가 자기가 아는 버전이 아니면 그 메시지를 오류로 처리한다.
- 같은 버전 안에서는 필드를 더할 수만 있다. 받는 쪽은 모르는 필드를 무시한다.
- 선택 필드(`parentId`, `slot`)는 값이 없으면 빼서 보낸다. 받는 쪽은 `null`도 없는 것으로 본다.
- 필드의 뜻·타입을 바꾸거나 `op`를 지우면 `v`를 올린다.
- 모르는 `op`는 오류다.
