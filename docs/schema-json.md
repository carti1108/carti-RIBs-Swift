# 스키마 JSON version 3

계약(피처의 상태·액션과 그 안의 이름 있는 타입)을 코어 언어와 상관없이 적는 형식이다. [wire 명세](wire-format.md)의 일부다.

- 이 레포의 bridge-gen은 Swift 계약에서 이 형식을 쓴다(`--schema-out`).
- 이 형식만 읽어 TS·Kotlin 셸 생성물을 만들 수도 있다(`--schema-in`). Swift 소스가 없는 코어(carti-RIBs-KMP의 `WireSchema.build`)도 이 형식을 내면 같은 셸 생성물을 쓴다.
- `--schema-in`으로는 Swift 코덱(`--swift-out`)을 만들지 않는다. 스키마에는 Swift 타입이 없다.

번호를 바꾸는 규칙은 [버전 규칙](wire-format.md#버전-규칙)과 같다(ADR-0042).

## 맨 위

```json
{
  "version": 3,
  "features": [ /* 피처 */ ],
  "types": [ /* 이름 있는 타입 */ ],
  "shellCapabilities": [ /* 셸 기능. 없으면 필드를 뺀다 */ ]
}
```

| 필드 | 타입 | 설명 |
|---|---|---|
| `version` | 정수 | `3`. `--schema-in`은 다른 값을 오류로 본다 |
| `features` | 배열 | 피처. 순서는 생성물 순서다 |
| `types` | 배열 | 피처와 셸 기능이 쓰는 이름 있는 struct·enum. 순서는 생성물 순서다 |
| `shellCapabilities` | 배열 | 선택. 코어가 `request`로 부르는 셸 기능([셸 기능](#셸-기능)). 없으면 셸 기능이 없다 |

## 피처

```json
{
  "name": "Sample",
  "interfaceModule": "BridgeGenSampleInterface",
  "stateType": "SampleViewState",
  "actionType": "SampleViewAction",
  "slots": ["main", "aside"],
  "stateFields": [{ "name": "title", "type": { "primitive": "string" } }],
  "actions": [{ "name": "close", "params": [] }]
}
```

| 필드 | 필수 | 설명 |
|---|---|---|
| `name` | 예 | 계약 이름. wire `mount.feature`에 쓰인다 |
| `interfaceModule` | 아니오 | Swift 코어 전용. 계약을 선언한 Swift 모듈. 없으면 빈 문자열로 읽는다 |
| `stateType`, `actionType` | 예 | 상태·액션 타입 이름. 셸 생성물의 타입 이름이 된다 |
| `slots` | 예 | 자식 화면을 둘 슬롯 이름. 자식이 없으면 `[]`(ADR-0041) |
| `stateFields` | 예 | 상태의 필드([필드](#필드와-case)) |
| `actions` | 예 | 액션의 case([필드와 case](#필드와-case)). wire에서는 연관값이 없어도 늘 `{"kind": …}` 객체다 |

## 셸 기능

```json
{
  "name": "HTTPTransport",
  "methods": [
    { "name": "send", "params": [{ "label": null, "name": "request", "type": { "named": "HTTPRequest" } }],
      "returnType": { "named": "HTTPResponse" }, "errorType": "HTTPTransportError" }
  ]
}
```

| 필드 | 설명 |
|---|---|
| `name` | 셸 기능 이름. wire `request.port`에 쓰인다 |
| `methods[].name` | 함수 이름. wire `request.method`에 쓰인다 |
| `methods[].params` | 인자([필드와 case](#필드와-case)의 인자와 같다). `name`이 `request.args`의 키다 |
| `methods[].returnType` | 반환 타입. 없으면 `null`이고 `success`에 `value`가 없다 |
| `methods[].errorType` | 오류 타입 이름. `types`의 enum이어야 한다. `failure.error`에서는 늘 `{"kind": …}` 객체다 |

## 이름 있는 타입

```json
{ "name": "Tag", "kind": "struct", "fields": [{ "name": "label", "type": { "primitive": "string" } }] }
{ "name": "Priority", "kind": "enum", "rawType": "int32", "cases": [{ "name": "low", "rawValue": "1", "params": [] }] }
```

| 필드 | 설명 |
|---|---|
| `name` | 타입 이름. 계약 안에서 하나다. 제네릭은 인자를 채운 하나로만 나온다(ADR-0040) |
| `kind` | `struct` 또는 `enum` |
| `fields` | struct의 필드 |
| `rawType` | enum만. `string`, `int32`, `null`(raw 값 없음) |
| `cases` | enum의 case |

## 필드와 case

- 필드: `{ "name": 이름, "type": 타입 }`. 이름이 wire 객체의 키다.
- case: `{ "name": case 이름, "rawValue": raw 값?, "params": [인자] }`.
  - `rawValue`는 raw 값 enum에만 있고 늘 문자열이다(`int32`면 `"1"`).
  - 인자: `{ "label": 이름 | null, "name": wire 키, "type": 타입 }`. `label`은 Swift 코어 전용이다. `null`은 Swift의 이름 없는 연관값이고, `name`은 `value`(하나)·`arg0`…이다. `label` 키가 없으면 `name`과 같은 것으로 읽는다.
  - `name`이 `kind`인 인자는 쓸 수 없다. wire의 판별 필드다.

## 타입 표기

키 하나짜리 객체다.

| 표기 | 뜻 |
|---|---|
| `{ "primitive": 중립 이름 }` | [값 표](wire-format.md#값)의 중립 이름(`bool`, `int8`…`uint64`, `float32`, `float64`, `decimal`, `string`, `url`, `uuid`, `timestamp-ms`, `bytes`) |
| `{ "optional": T }` | 값 또는 `null` |
| `{ "array": T }`, `{ "set": T }` | 배열 |
| `{ "dictionary": { "key": K, "value": V } }` | 키가 `string`·문자열 raw 값 enum이면 객체, 그 밖이면 `[{key, value}]` |
| `{ "named": 이름 }` | `types`에 있는 타입 |
| `{ "mapped": 이름 }` | Swift 코어 `--type-map`으로 wire 형태를 정한 타입. `--schema-in`에도 같은 `--type-map`을 넘겨야 한다 |

## 순서

배열 순서는 생성물의 선언 순서가 된다. Swift 코어는 소스의 선언 순서로, Kotlin 코어는 `kind` 이름순·처음 쓰인 순서로 쓴다(KMP ADR-0020). 순서가 달라도 wire는 같다.
