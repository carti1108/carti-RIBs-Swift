# 채널 wire format v1 (초안)

Web·Android 호스트와 공유 Swift 코어가 주고받는 메시지 형식이다. 결정의 이유는 [ADR-0037](adr/ADR-0037-single-json-channel-per-app.md)에 있다. Swift 구현은 `Sources/RIBsChannel`이다.

## 채널

- 앱당 채널 하나. 호스트는 두 함수만 구현한다.
  - 코어 → 호스트: `send(message: String)`
  - 호스트 → 코어: `receive(message: String)`
- 메시지 하나는 UTF-8 JSON 객체 하나다.
- 한 방향의 메시지는 보낸 순서대로 도착해야 한다. 두 방향 사이의 순서는 보장하지 않는다.
- 코어는 메시지를 메인 액터에서 처리한다. 호스트는 `receive`를 UI 스레드(Web은 유일한 스레드, Android는 메인 루퍼)에서 부른다.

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

`result`는 셋 중 하나다(포트 프록시는 #45에서 만든다).

```json
{"kind": "success", "value": …}
{"kind": "failure", "error": {…}}
{"kind": "transport", "message": "설명"}
```

`failure`는 포트 함수가 선언한 오류 타입의 값이다. 플랫폼이 만드는 오류(네트워크 끊김, 호스트 예외)는 모두 `transport`다.

### 예

```json
{"v":1,"op":"mount","screenId":"1","feature":"LoggedOut"}
{"v":1,"op":"render","screenId":"1","state":{"errorMessage":null,"isLoading":false}}
{"v":1,"op":"action","screenId":"1","action":{"kind":"loginTapped","rawName":"kim"}}
{"v":1,"op":"unmount","screenId":"1"}
```

## 화면 수명

- 코어는 화면이 활성일 때 `mount`, 비활성이 될 때 `unmount`를 보낸다. 호스트는 첫 `render`를 받기 전까지 그 화면을 그리지 않는다.
- 같은 `screenId`가 `unmount` 뒤에 다시 `mount`될 수 있다. 호스트는 새 화면처럼 다룬다.
- `mount` 전이나 `unmount` 뒤에 온 그 id의 `action`은 코어가 버린다.

### 1단계 배치 (임시, #46에서 없앰)

`parentId`·`slot`을 아직 보내지 않는다. 자리는 코어가 정하고 호스트는 그 자리를 찾아 그린다.

- Web: 코어가 만든 요소에 `data-screen-id="<screenId>"`가 붙어 있다. `mount`를 받을 때 그 요소는 문서 안에 있다(아직 배치 전이면 숨긴 `#ribsChannelParking` 안).
- Android: 화면 트리 노드의 `channelScreenId`가 그 노드의 `screenId`다.

## 값

`state`·`action`·`args`·`result` 안의 값은 bridge-gen이 Swift 타입에서 만든 형식을 따른다.

| Swift | JSON |
|---|---|
| `Bool` | `true`/`false` |
| `Int`, `Int8`~`Int32`, `UInt8`~`UInt32`, `Double`, `Float` | 숫자 |
| `String`, `URL`, `UUID` | 문자열 |
| `Date` | epoch 밀리초 숫자 |
| `Data` | base64 문자열 |
| `Optional` | 값 또는 `null` |
| `Array`, `Set` | 배열(`Set`은 원소가 순서를 가지면 정렬) |
| `[String: V]` | 객체 |
| struct | 프로퍼티 이름을 키로 한 객체 |
| raw 값을 명시한 enum | raw 값 |
| 그 밖의 enum | `{"kind": "케이스 이름", 연관값 이름: 값, …}` |

`Int64`·`UInt64`·`Decimal`, 문자열이 아닌 키의 딕셔너리는 #43에서 정한다.

## 버전 규칙

- 받는 쪽은 `v`가 자기가 아는 버전이 아니면 그 메시지를 오류로 처리한다.
- 같은 버전 안에서는 필드를 더할 수만 있다. 받는 쪽은 모르는 필드를 무시한다.
- 선택 필드(`parentId`, `slot`)는 값이 없으면 빼서 보낸다. 받는 쪽은 `null`도 없는 것으로 본다.
- 필드의 뜻·타입을 바꾸거나 `op`를 지우면 `v`를 올린다.
- 모르는 `op`는 오류다.
