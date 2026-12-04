# carti-RIBs-Swift

[uber/RIBs-iOS](https://github.com/uber/RIBs-iOS)를 순수 Swift로 옮긴 크로스플랫폼 RIBs 코어입니다.

1. 셸(뷰, 셸 기능 구현, 앱 진입점)을 뺀 모든 로직을 모든 플랫폼에서 공유합니다.
2. 아키텍처는 RIBs입니다. 이름과 생명주기 순서는 uber/RIBs-iOS를 따릅니다(ADR-0001).
3. 코어와 셸의 경계는 [Crux](https://github.com/redbadger/crux)를 참고합니다. iOS·macOS 셸은 Swift 타입을 직접 쓰고, Web·Android 셸은 앱당 채널 하나로 JSON 메시지를 주고받습니다.

범위와 경계는 [구조 문서](docs/architecture.md)에 있습니다.

RIBs-iOS에 없는 확장이 두 가지 있습니다. 루트를 붙였다 떼는 `Router.mount`/`RibMount`, 트리 상태를 저장·복원하는 `RibState`입니다. RIBs-Android에서 가져왔고, 쓰지 않으면 RIBs-iOS와 같게 동작합니다(ADR-0016).

- Swift 6 언어 모드, 엄격한 동시성, 생명주기 타입은 `@MainActor`
- Swift Concurrency만 사용(Rx·Combine 없음). 비동기 작업은 `Interactor.task(_:)`로 활성 구간에 묶음
- 코어 타깃 `RIBs`는 Foundation 없이 표준 라이브러리만 사용
- 수동 DI(`Component<Dependency>`), 불투명한 `ViewControllable`

## 요구 사항

| 대상 | 툴체인 |
|---|---|
| macOS·iOS, Linux | Swift 6.2 이상 |
| Wasm, Android | swift.org 툴체인 6.4.2와 해당 Swift SDK(`swift-6.4.2-RELEASE_wasm`, `swift-6.4.2-RELEASE_android`) |
| Windows | swift.org 툴체인 6.4.2, Visual Studio Build Tools 2022 |

플랫폼별 검증 범위와 Windows·Linux 빌드 방법은 [빌드 문서](docs/building.md)에 있습니다.

## 사용

```swift
.package(url: "https://github.com/carti1108/carti-RIBs-Swift.git", .upToNextMinor(from: "0.3.0"))
// target dependencies: ["RIBs"]
```

1.0 전에는 마이너 버전이 올라가면 호환이 깨질 수 있습니다(0.2 → 0.3이 그랬습니다). 그래서 `.upToNextMinor`로 마이너 버전을 고정합니다.

## 빌드

```sh
swift build
swift test
scripts/check-api.sh   # 공개 API 덤프 비교(macOS)
```

## 샘플

| 샘플 | 위치 | 플랫폼 | 셸 경계 |
|---|---|---|---|
| Login | [Samples/iOSLogin](Samples/iOSLogin/README.md) | iOS (SwiftUI) | 직접 호출(`LoginShared` 트리를 Swift 타입으로) |
| µFeature (TodoModular) | [Samples/TodoModular](Samples/TodoModular/README.md) | [iOS](Samples/TodoModular/iOS/README.md), [웹](Samples/TodoModular/Web/README.md), [Android](Samples/TodoModular/Android/README.md) | iOS는 직접 호출, 웹·Android는 앱 채널 |

Login은 로그인 → 할 일 목록 → 상세 흐름을 가장 작게 보여 줍니다. TodoModular는 같은 흐름을 피처마다 Interface·Impl·Testing 모듈로 나누고 HTTP로 할 일 API를 부릅니다.

실행 방법과 구조는 각 샘플의 README에 있습니다. CI가 무엇을 검사하는지는 [빌드 문서](docs/building.md#ci)에 있습니다.

## 새 RIB 만들기

```sh
# 한 모듈 안에 RIB 하나
swift package --allow-writing-to-package-directory new-rib \
  --name Profile --sources Sources/App --tests Tests/AppTests --module App [--swiftui Sources/AppUI]

# µFeature 피처 하나(Interface·Impl·Testing·Tests 디렉터리)
swift package --allow-writing-to-package-directory new-rib \
  --feature Profile [--root Features] [--prefix Feature] [--swiftui iOS/Features/Profile] [--channel Channel/Sources]

# 채널 뷰 팩토리만(공유 코드와 채널 조립이 다른 패키지일 때)
swift package --allow-writing-to-package-directory new-rib \
  --connect Profile --channel Channel/Sources
```

- 뷰 계약은 코어의 `StateViewContract<XxxViewState, XxxViewAction>`(자식 화면을 두면 `SlotViewContract`) typealias로 만듭니다(ADR-0048). 뷰는 `render(_:)`로 상태를 받고 `onAction`으로 액션을 올립니다. 라이브러리가 이 모양을 강제하지는 않습니다.
- `--swiftui`를 주면 순수 뷰(`XxxView`, SwiftUI만 import)와 어댑터(`XxxScreen`)를 따로 만듭니다. 피처 모드에서는 `UI/`와 `Adapter/` 아래에 둡니다.
- `--channel <소스 디렉터리>`는 Web·Android가 같이 쓰는 채널 뷰 팩토리(`XxxChannelViewFactory`)를 만듭니다. 화면은 `RIBsChannel`의 범용 `StateChannelViewControllable`·`SlotChannelViewControllable`이라 플랫폼별 화면 파일이 없습니다(ADR-0048). `--feature`에 함께 주거나, 공유 코드와 채널 조립이 다른 패키지면 `--connect`로 따로 만듭니다.
  - 상태·액션 코덱은 bridge-gen이 플랫폼마다 만들므로, 팩토리는 코덱으로 채널 화면을 만드는 클로저를 받습니다. 조립 쪽에 넣을 줄을 출력하고, Compose·JS 뷰는 만들지 않습니다.
  - `--android`·`--web`은 없어졌습니다.
- 피처 모드는 `Package.swift`를 고치지 않고 넣을 줄을 출력합니다.
- 이미 있는 파일은 덮어쓰지 않습니다.

## 문서

- [구조](docs/architecture.md)
- [용어집](docs/glossary.md)
- [채널 wire format](docs/wire-format.md)
- [빌드와 검증](docs/building.md)
- [원본 대비 비교](docs/upstream-comparison.md)
- [ADR 목록](docs/adr/README.md)
- [작업 규칙](AGENTS.md)

## 라이선스

[uber/RIBs-iOS](https://github.com/uber/RIBs-iOS)(Copyright (c) 2017 Uber Technologies)의 설계와 API를 바탕으로 다시 구현한 파생 프로젝트이며, Apache License 2.0으로 배포합니다. 전문은 [LICENSE.txt](LICENSE.txt)를 참고하세요. Uber의 공식 프로젝트가 아닙니다.
