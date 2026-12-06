// swift-tools-version: 6.0
import PackageDescription

// µFeature 샘플의 공유 패키지(ADR-0024, ADR-0049). 화면 피처마다 Interface·Impl·Testing·Tests 타깃을 두고,
// 화면이 아닌 것은 Core/{Domain, Data, Infrastructure, Testing}/<영역>에 둔다. 화면은 <영역>Domain만 안다.
// 실제 Impl과 Data·Infrastructure 구현을 잇는 곳은 TodoAppRoot 하나다.
// 경계 검사: scripts/check-sample-boundaries.sh (ADR-0028). SwiftPM의 --explicit-target-dependency-import-check는
// macOS 호스트 빌드에서만 Impl 간 import를 잡는다(Windows와 Wasm 빌드에서는 잡지 못한다).

let ribs: Target.Dependency = .product(name: "RIBs", package: "RIBs")

/// 피처 하나의 타깃 4개. `interfaces`는 이 피처가 아는 다른 피처의 Interface 이름(예: "TodoList"),
/// `areas`는 이 피처가 쓰는 업무 영역 이름(예: "Todo")이다. 영역마다 `<영역>Domain`과 `<영역>Testing`을 잇는다.
func feature(_ name: String, interfaces: [String] = [], areas: [String]) -> [Target] {
    let path = "Features/\(name)"
    let interface = "Feature\(name)Interface"
    let otherInterfaces = interfaces.map { Target.Dependency.target(name: "Feature\($0)Interface") }
    let otherTestings = interfaces.map { Target.Dependency.target(name: "Feature\($0)Testing") }
    let domains: [Target.Dependency] = areas.map { .target(name: "\($0)Domain") }
    let testings: [Target.Dependency] = ["PresentationCommonTesting", "TimeTesting"] + areas.map { .target(name: "\($0)Testing") }
    return [
        .target(name: interface, dependencies: [ribs] + domains + otherInterfaces, path: "\(path)/Interface"),
        .target(
            name: "Feature\(name)",
            dependencies: [ribs, "PresentationCommon", .target(name: interface)] + domains + otherInterfaces,
            path: "\(path)/Sources"
        ),
        .target(
            name: "Feature\(name)Testing",
            dependencies: [ribs, .target(name: interface)] + domains + testings + otherInterfaces,
            path: "\(path)/Testing"
        ),
        .testTarget(
            name: "Feature\(name)Tests",
            dependencies: [ribs] + domains + testings + [
                .target(name: interface), .target(name: "Feature\(name)"), .target(name: "Feature\(name)Testing"),
            ] + otherInterfaces + otherTestings,
            path: "\(path)/Tests"
        ),
    ]
}

let features = ["LoggedOut", "LoggedIn", "TodoList", "TodoDetail"]
let featureTargets =
    feature("LoggedOut", areas: ["Auth"])
    + feature("LoggedIn", interfaces: ["TodoList", "TodoDetail"], areas: ["Auth", "Todo"])
    + feature("TodoList", areas: ["Todo"])
    + feature("TodoDetail", areas: ["Todo"])

/// 플랫폼(Tuist 등)이 모듈별로 받을 수 있도록 테스트가 아닌 타깃마다 제품을 둔다.
let libraryNames = [
    "NetworkInfrastructure", "TimeInfrastructure", "TimeTesting",
    "AuthDomain", "AuthData", "AuthInfrastructure", "AuthTesting",
    "TodoDomain", "TodoData", "TodoInfrastructure", "TodoTesting",
    "PresentationCommon", "PresentationCommonTesting", "TodoShellTesting", "TodoAppRoot", "TodoChannelViews",
]
    + features.flatMap { ["Feature\($0)Interface", "Feature\($0)", "Feature\($0)Testing"] }

let package = Package(
    name: "TodoModularShared",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: libraryNames.map { .library(name: $0, targets: [$0]) },
    dependencies: [
        .package(name: "RIBs", path: "../../.."),
    ],
    targets: [
        // 기술 Infrastructure(ADR-0049). 플랫폼이 구현하는 HTTP 전송 프로토콜과 공용 HTTP 부품, 시계.
        .target(
            name: "NetworkInfrastructure",
            dependencies: [.product(name: "RIBsChannel", package: "RIBs")],
            path: "Core/Infrastructure/Network/Sources"
        ),
        .testTarget(
            name: "NetworkInfrastructureTests",
            dependencies: ["NetworkInfrastructure", "TimeTesting", "TodoShellTesting"],
            path: "Core/Infrastructure/Network/Tests"
        ),
        .target(name: "TimeInfrastructure", path: "Core/Infrastructure/Time/Sources"),
        .target(name: "TimeTesting", dependencies: ["TimeInfrastructure"], path: "Core/Testing/Time"),
        // Auth 영역(ADR-0049). 세션 시간은 Domain의 의존 프로토콜 SessionClock을 Infrastructure가 시계로 구현한다.
        .target(name: "AuthDomain", path: "Core/Domain/Auth/Sources"),
        .testTarget(name: "AuthDomainTests", dependencies: ["AuthDomain", "TimeTesting"], path: "Core/Domain/Auth/Tests"),
        .target(name: "AuthData", dependencies: ["AuthDomain"], path: "Core/Data/Auth/Sources"),
        .target(
            name: "AuthInfrastructure",
            dependencies: ["AuthData", "AuthDomain", "TimeInfrastructure"],
            path: "Core/Infrastructure/Auth/Sources"
        ),
        .testTarget(
            name: "AuthInfrastructureTests",
            dependencies: ["AuthInfrastructure", "AuthDomain", "TimeTesting"],
            path: "Core/Infrastructure/Auth/Tests"
        ),
        .target(name: "AuthTesting", dependencies: ["AuthDomain", "AuthData"], path: "Core/Testing/Auth"),
        // Todo 영역(ADR-0049). Domain ← Data ← Infrastructure. Foundation은 Infrastructure에만 쓴다.
        .target(name: "TodoDomain", path: "Core/Domain/Todo/Sources"),
        .testTarget(name: "TodoDomainTests", dependencies: ["TodoDomain", "TodoTesting"], path: "Core/Domain/Todo/Tests"),
        .target(name: "TodoData", dependencies: ["TodoDomain"], path: "Core/Data/Todo/Sources"),
        .testTarget(
            name: "TodoDataTests",
            dependencies: ["TodoData", "TodoDomain", "TodoTesting", "TimeTesting"],
            path: "Core/Data/Todo/Tests"
        ),
        .target(
            name: "TodoInfrastructure",
            dependencies: ["TodoData", "TodoDomain", "NetworkInfrastructure", "TimeInfrastructure"],
            path: "Core/Infrastructure/Todo/Sources"
        ),
        .testTarget(
            name: "TodoInfrastructureTests",
            dependencies: [
                "TodoInfrastructure", "TodoData", "TodoDomain", "NetworkInfrastructure",
                "TodoTesting", "TimeTesting", "TodoShellTesting",
            ],
            path: "Core/Infrastructure/Todo/Tests"
        ),
        .target(name: "TodoTesting", dependencies: ["TodoDomain", "TodoData"], path: "Core/Testing/Todo"),
        // 화면 피처가 함께 쓰는 표현 계층 도구(ADR-0049). 두 번째 화면이 필요로 할 때 만든다.
        .target(name: "PresentationCommon", dependencies: [ribs], path: "Features/Common/Sources"),
        .target(name: "PresentationCommonTesting", dependencies: [ribs], path: "Features/Common/Testing"),
        // bridge-gen --swift-testing-out이 만든 셸 기능 기록기(ADR-0044). 생성 파일이 계약 파일의 import를 그대로 가져와 피처 Interface도 잇는다.
        .target(
            name: "TodoShellTesting",
            dependencies: ["AuthDomain", "TodoDomain", "NetworkInfrastructure", .product(name: "RIBsChannel", package: "RIBs")]
                + features.map { Target.Dependency.target(name: "Feature\($0)Interface") },
            path: "Core/Testing/Shell"
        ),
        // 채널 render 비용 측정(docs/building.md). 코덱은 bridge-gen 생성물을 Bench/Generated에 둔다(CI가 --check).
        .executableTarget(
            name: "TodoChannelBench",
            dependencies: ["AuthDomain", "TodoDomain", "NetworkInfrastructure", .product(name: "RIBsChannel", package: "RIBs")]
                + features.map { Target.Dependency.target(name: "Feature\($0)Interface") },
            path: "Bench"
        ),
        // Web·Android가 같이 쓰는 범용 채널 화면 팩토리(ADR-0048).
        .target(
            name: "TodoChannelViews",
            dependencies: [ribs, .product(name: "RIBsChannel", package: "RIBs")]
                + features.map { Target.Dependency.target(name: "Feature\($0)Interface") },
            path: "Channel/Sources"
        ),
        .target(
            name: "TodoAppRoot",
            dependencies: [
                ribs, "AuthDomain", "AuthData", "AuthInfrastructure", "TimeInfrastructure",
                "TodoDomain", "TodoData", "TodoInfrastructure", "NetworkInfrastructure",
            ] + features.flatMap {
                [Target.Dependency.target(name: "Feature\($0)Interface"), .target(name: "Feature\($0)")]
            },
            path: "App/Sources"
        ),
        .testTarget(
            name: "TodoAppRootTests",
            dependencies: [
                ribs, "AuthTesting", "TimeTesting", "TodoDomain", "TodoInfrastructure", "TodoTesting",
                "NetworkInfrastructure", "TodoShellTesting", "TodoAppRoot",
            ] + features.flatMap {
                [Target.Dependency.target(name: "Feature\($0)Interface"), .target(name: "Feature\($0)Testing")]
            },
            path: "App/Tests"
        ),
    ] + featureTargets,
    swiftLanguageModes: [.v6]
)
