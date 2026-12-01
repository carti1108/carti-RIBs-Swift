### ADR-0038 wire v1 값 규칙: 64비트 정수·Decimal은 문자열, 키 종류별 딕셔너리 모양, 사용자 타입 매핑
- 상태: 채택
- 날짜: 2026-12-01
- 배경:
  - bridge-gen 0.2.x는 `Int64`를 JSON 숫자로 보냈다. JS `number`는 2^53을 넘는 정수를 정확히 담지 못해 Web에서 할 일 id 같은 값이 바뀔 수 있다.
  - 딕셔너리는 `String` 키만 지원했다. enum·정수 키 딕셔너리를 쓰려면 계약을 바꿔야 했다.
  - Swift 타입마다 wire가 하나여야 Web·Android·Swift가 같은 픽스처로 호환을 확인할 수 있다(#40의 결정 4).
  - 생성 코덱이 JSON 문자열을 만들고 채널이 다시 파싱하는 단계가 있었다(ADR-0037의 1단계).
- 결정:
  1. `Int64`·`UInt64`는 10진 문자열, `Decimal`은 `-?[0-9]+(\.[0-9]+)?` 문자열로 보낸다. 0.2.x와 wire가 달라진다.
  2. TS에서 `Int64`·`UInt64`는 브랜드 문자열(`string & { readonly __brand: "Int64" }`)이다. 생성 TS는 계속 타입 선언뿐이고 `JSON.parse` 결과를 그대로 쓴다. 계산이 필요하면 쓰는 쪽이 `BigInt(value)`로 바꾼다.
  3. 딕셔너리 키가 `String`이면 객체, String raw 값 enum이면 raw 값을 키로 한 객체, 그 밖이면 `[{"key", "value"}]` 배열이다. 배열은 키가 순서를 가지면 정렬한다. 컬렉션·Optional 키는 생성 단계에서 거절한다.
  4. 디코딩은 정보를 잃는 값을 오류로 던진다(범위 밖 정수, 소수가 든 정수, 잘못된 `Decimal`·Base64·UUID, 중복 키). 인코딩의 NaN·무한대는 계약 위반으로 멈춘다.
  5. `--type-map <json>`으로 Swift 타입마다 wire 기본형(`string`·`number`·`bool`), Swift 변환 식, TS 타입, Kotlin 타입·변환 식을 정한다. 언어별 항목이 없으면 wire 타입을 그대로 쓴다. 매핑은 같은 이름의 선언보다 우선한다.
  6. 생성 Swift 코덱은 `RIBsChannel.JSONValue`로 값을 주고받는다. 계약 타입 이름(`Channel` 등)과 겹치지 않도록 `import enum RIBsChannel.JSONValue`로 그 타입만 가져온다. 피처마다 양방향 함수(상태 인코딩·디코딩, 액션 인코딩·디코딩)를 만든다.
  7. 세 언어는 `Fixtures/wire`의 같은 파일로 왕복·손실 변환을 확인한다. Kotlin은 샘플 Android `bridge` 모듈의 JVM 테스트, TS는 샘플 Web의 node 테스트에서 돈다.
- 고려했던 대안:
  (1) `Int64`를 계속 숫자로 두기: Swift·Kotlin은 문제가 없지만 TS에서 값이 바뀐다. 경고만 하면 grep 같은 사용처가 id를 잘못 다룰 때까지 모른다.
  (2) TS를 `bigint`로 바꾸기: `JSON.parse`가 `bigint`를 만들지 않으므로 TS에도 디코더·인코더를 생성해야 하고 어댑터마다 변환을 거쳐야 한다. 생성 TS가 타입 선언뿐이라는 성질(ADR-0026)을 잃는다.
  (3) 모든 딕셔너리를 `[{key, value}]`로 보내기: 모양은 하나지만 가장 흔한 `String` 키가 읽기 어려워지고 TS에서 `Record`를 쓸 수 없다.
  (4) 비문자열 키를 문자열로 바꿔 객체로 보내기(Protobuf JSON 매핑 방식): 정수 키는 되지만 struct·UUID 키는 문자열 표현을 따로 정해야 하고 디코딩 때 다시 해석해야 한다.
  (5) 사용자 타입을 계약에서 프로토콜(`BridgeWireConvertible` 등)로 표시하기: 계약 모듈이 bridge-gen 쪽 타입을 알아야 한다. 매핑 파일은 계약을 바꾸지 않는다.
  (6) TS·Kotlin 픽스처 테스트를 레포 루트의 전용 프로젝트에 두기: 샘플과 떨어지지만 package.json·Gradle 설정이 새로 생긴다. 샘플에는 이미 node·Gradle 테스트 환경이 있다.
- 결과:
  - 0.3.0의 호환 깨짐: `Int64`·`UInt64` 필드의 wire와 TS 타입, 스키마 JSON(`--schema-out`)의 딕셔너리 모양(`{ "key", "value" }`), 생성 Swift 함수(문자열 대신 `JSONValue`, 오류 case 이름). 기존 생성물은 다시 만들어야 한다.
  - TodoModular 샘플에서 `Todo.id`·`sessionSeconds`가 TS에서 `Int64`가 됐다. 순수 뷰는 id를 불투명한 `string`으로 받고 어댑터가 브랜드를 붙인다.
  - CI `linux` 잡이 샘플 생성물을 `bridge-gen --check`로 확인한다.
  - Kotlin `Int`는 여전히 32비트다. Swift `Int`의 큰 값이 필요하면 계약에서 `Int64`를 쓴다.
- 관련: ADR-0026, ADR-0027, ADR-0037
