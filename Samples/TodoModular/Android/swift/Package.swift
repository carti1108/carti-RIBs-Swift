// swift-tools-version: 6.1
import PackageDescription

// TodoModular Android 앱에 넣을 Swift 라이브러리(libTodoModularBridge.so) 하나(ADR-0024).
// Swift 런타임은 SDK의 .so로 함께 싣는다. 피처 화면은 Web과 같이 공유 패키지의 범용 채널 화면 팩토리(TodoChannelViews)를 쓴다(ADR-0048).
//   TodoAndroidSupport      루트 화면(채널 화면 기반 클래스는 RIBsChannel, ADR-0047)
//   TodoModularAndroid      전체 앱과 피처별 단독 실행(demo) 조립. 호스트에서 테스트한다.
//   TodoModularBridge       손으로 쓴 JNI 진입점(`@_cdecl`)과 앱 채널(ADR-0037, ADR-0043)

let ribs: Target.Dependency = .product(name: "RIBs", package: "RIBs")
let ribsAndroid: Target.Dependency = .product(name: "RIBsAndroid", package: "RIBs")
let ribsChannel: Target.Dependency = .product(name: "RIBsChannel", package: "RIBs")
let features = ["LoggedOut", "LoggedIn", "TodoList", "TodoDetail"]

func shared(_ name: String) -> Target.Dependency { .product(name: name, package: "TodoModularShared") }

let package = Package(
    name: "TodoModularAndroidSwift",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "TodoModularBridge", type: .dynamic, targets: ["TodoModularBridge"]),
    ],
    dependencies: [
        .package(name: "RIBs", path: "../../../.."),
        .package(name: "TodoModularShared", path: "../../Shared"),
    ],
    targets: [
        .target(name: "TodoAndroidSupport", dependencies: [ribs, ribsAndroid, ribsChannel]),
        .target(
            name: "TodoModularAndroid",
            dependencies: [
                ribs, ribsAndroid, ribsChannel, "TodoAndroidSupport",
                shared("AuthDomain"), shared("AuthData"), shared("AuthInfrastructure"), shared("TimeInfrastructure"),
                shared("TodoData"), shared("TodoTesting"), shared("PresentationCommonTesting"), shared("TodoAppRoot"),
                shared("TodoChannelViews"),
            ]
                + features.flatMap { name -> [Target.Dependency] in
                    [shared("Feature\(name)Interface"), shared("Feature\(name)"), shared("Feature\(name)Testing")]
                }
        ),
        .target(
            name: "TodoModularBridge",
            dependencies: [
                "TodoModularAndroid", "TodoAndroidSupport", ribsAndroid, ribsChannel,
                shared("AuthDomain"), shared("AuthInfrastructure"), shared("NetworkInfrastructure"), shared("TimeInfrastructure"),
                shared("TodoDomain"), shared("TodoInfrastructure"), shared("TodoChannelViews"),
            ] + features.map { shared("Feature\($0)Interface") }
        ),
        .testTarget(
            name: "TodoModularAndroidTests",
            dependencies: [
                "TodoModularAndroid", "TodoAndroidSupport", ribs, ribsChannel,
                shared("AuthTesting"), shared("TimeTesting"), shared("TodoChannelViews"),
            ] + features.map { shared("Feature\($0)Interface") }
        ),
    ],
    swiftLanguageModes: [.v6]
)
