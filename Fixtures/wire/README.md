# wire v1 공용 픽스처

`docs/wire-format.md`의 값 규칙과 envelope을 세 언어가 같은 파일로 확인한다(#43).

- `values/`: 테스트용 계약(`Tests/BridgeGenFixtures/Sample/Interface/SampleInterface.swift`)의 값. 디코딩한 뒤 다시 인코딩하면 원본과 같은 JSON 값이어야 한다(키 순서·공백은 보지 않는다).
  - `SampleViewState.json`: 상태 하나
  - `SampleViewAction.json`: 액션 case마다 하나씩 든 배열
- `invalid/SampleViewAction.json`: 디코딩이 실패해야 하는 액션 배열. 정보를 잃는 값(범위 밖 정수, 소수가 든 정수, 숫자로 온 `Int64`, 잘못된 `Decimal`)과 모르는 case다. TS 생성물은 타입 선언뿐이라 이 파일을 쓰지 않는다.
- `envelopes/`: 채널 메시지 여섯 종류.

쓰는 곳: Swift `Tests/BridgeGenRoundTripTests`, `Tests/RIBsChannelTests`, TS `Samples/TodoModular/Web/wire-test/`, Kotlin `Samples/TodoModular/Android/bridge/src/test/`.
