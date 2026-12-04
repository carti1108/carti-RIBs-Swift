# TodoModular Android 앱 (Compose)

µFeature 샘플([개요](../README.md))의 Android 앱입니다. 공유 패키지(`../Shared`)를 Android용 `.so`로 교차 빌드하고, 화면은 피처별 Compose 모듈이 그립니다. 화면 트리, 화면 상태와 입력, 셸 기능 요청·응답은 모두 앱 채널 하나로 오갑니다(ADR-0037, ADR-0041, ADR-0043). Kotlin과 Swift 사이는 손으로 쓴 JNI 함수 몇 개뿐입니다.

## 구조

| 위치 | 내용 |
|---|---|
| `swift/Sources/FeatureXxxAndroid` | 피처의 Android 화면(뷰 계약 구현)과 뷰 팩토리 |
| `swift/Sources/TodoAndroidSupport` | 루트 화면. 피처 화면은 `RIBsChannel`의 `ChannelViewControllable`을 상속합니다(ADR-0047) |
| `swift/Sources/TodoModularAndroid` | 앱 컨트롤러, 전체 앱과 피처별 데모 조립 |
| `swift/Sources/TodoModularBridge` | JNI 진입점(`@_cdecl`)과 앱 채널 |
| `bridge` | Kotlin 쪽 브리지(`SwiftBridge`, `RibActivity`), `HttpUrlConnectionTransport`. Swift 교차 빌드를 Gradle에 잇습니다 |
| `feature/<피처>/ui` | 순수 Compose 뷰. 값과 콜백만 받습니다(ADR-0027) |
| `feature/<피처>/adapter` | 브리지를 구현하고 값을 순수 뷰에 넘기는 화면 |
| `feature/<피처>/demo` | 그 피처만 띄우는 데모 앱. 부모에게 갈 이벤트는 화면 아래에 보입니다. LoggedIn 데모의 자식은 가짜 의존성으로 만든 실제 목록·상세입니다 |
| `app` | 전체 앱(`MainActivity`)과 `HttpURLConnection` 전송 계측 테스트 |

앱에서 화면 종류를 피처 어댑터에 잇는 곳은 `MainActivity` 하나뿐입니다. Swift 메인 큐는 메인 Looper에 붙습니다(ADR-0010).

## 요구 사항

swift.org 툴체인 6.4.2, Swift SDK `swift-6.4.2-RELEASE_android`(NDK r30에 연결), Android SDK(API 37), JDK 21(Android Studio JBR). macOS와 Linux에서 확인했습니다. swift-java를 쓰지 않게 된 뒤로 Windows 호스트에서는 확인하지 않았습니다.

Swift SDK는 툴체인으로 설치한 뒤 번들 안의 스크립트로 NDK에 연결합니다.

```sh
swift sdk install https://download.swift.org/swift-6.4.2-release/android-sdk/swift-6.4.2-RELEASE/swift-6.4.2-RELEASE_android.artifactbundle.tar.gz \
  --checksum 4d6ad63ea74becd58e123ff58b1b48c3be5ec0db0dff0ea5abe37ac007dd3233
ANDROID_NDK_HOME=~/Library/Android/android-ndk-r30 \
  ~/Library/org.swift.swiftpm/swift-sdks/swift-6.4.2-RELEASE_android.artifactbundle/swift-android/scripts/setup-android-sdk.sh
```

## 빌드와 실행

```sh
export ANDROID_NDK_HOME=~/Library/Android/android-ndk-r30
export JAVA_HOME="/Applications/Android Studio.app/Contents/jbr/Contents/Home"
cd Samples/TodoModular/Android
(cd swift && swift test)                                         # 화면 객체와 앱 컨트롤러(호스트)
./gradlew :app:assembleDebug                                     # Swift .so(arm64-v8a)를 넣은 APK
./gradlew :app:connectedDebugAndroidTest -PswiftAbis=x86_64      # x86_64 에뮬레이터에서 전송 계측 테스트(CI는 돌리지 않음)
./gradlew :feature:todolist:demo:installDebug                    # 피처 데모 앱 설치
```

- Gradle 설정
  - `SWIFT_CLI`: swift 경로. 기본값은 위 툴체인, 없으면 PATH의 `swift`
  - `SWIFT_ANDROID_API`: 기본 28, `minSdk`와 같음
  - `-PswiftAbis=arm64-v8a,x86_64`: 기본 arm64-v8a
  - `SWIFT_EXEC`는 설정하지 않습니다. SwiftPM이 `swiftc` 경로로 읽어서, `swift`를 넣으면 manifest 컴파일이 깨집니다.
- 계측 테스트는 `HttpURLConnection` 전송을 기기 안의 로컬 서버로 확인합니다. UI 테스트는 두지 않습니다.

## 인텐트 값

| 키 | 동작 |
|---|---|
| `todoBaseUrl` | 할 일 API 서버 주소(`http://host:port/api`). 주면 Swift가 앱 채널로 요청하고 `HttpUrlConnectionTransport`가 `HttpURLConnection`으로 보냅니다(ADR-0033, ADR-0043). 없으면 앱 안의 샘플 서버를 씁니다 |
| `loginDelayMillis` | 로그인 응답 지연. 기본 800ms. 이름을 `fail`로 넣으면 로그인이 실패합니다 |

```sh
adb shell am start -n com.carti.ribs.samples.todomodular/.MainActivity --es todoBaseUrl http://10.0.2.2:8080/api
```

에뮬레이터에서 `10.0.2.2`는 호스트 컴퓨터입니다. 평문 HTTP는 디버그 빌드에서만 허용합니다(`app/src/debug/AndroidManifest.xml`). 릴리스 빌드는 `https` 주소를 씁니다.
