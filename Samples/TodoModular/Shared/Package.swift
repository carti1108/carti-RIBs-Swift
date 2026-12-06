// swift-tools-version: 6.0
import PackageDescription

// µFeature 샘플의 공유 패키지(ADR-0024). 피처마다 Interface·Impl·Testing·Tests 4개 타깃을 둔다.
// Impl은 자기 Interface, 자식 Interface, TodoCore만 의존한다. 실제 Impl을 잇는 곳은 TodoAppRoot 하나다.
// 경계 검사: scripts/check-sample-boundaries.sh (ADR-0028). SwiftPM의 --explicit-target-dependency-import-check는
// macOS 호스트 빌드에서만 Impl 간 import를 잡는다(Windows와 Wasm 빌드에서는 잡지 못한다).

let ribs: Target.Dependency = .product(name: "RIBs", package: "RIBs")

/// 피처 하나의 타깃 4개. `interfaces`는 이 피처가 아는 다른 피처의 Interface 이름(예: "TodoList")이다.
func feature(_ name: String, interfaces: [String] = []) -> [Target] {
    let path = "Features/\(name)"
    let interface = "Feature\(name)Interface"
    let otherInterfaces = interfaces.map { Target.Dependency.target(name: "Feature\($0)Interface") }
    let otherTestings = interfaces.map { Target.Dependency.target(name: "Feature\($0)Testing") }
    return [
        .target(name: interface, dependencies: [ribs, "TodoCore"] + otherInterfaces, path: "\(path)/Interface"),
        .target(
            name: "Feature\(name)",
            dependencies: [ribs, "TodoCore", .target(name: interface)] + otherInterfaces,
            path: "\(path)/Sources"
        ),
        .target(
            name: "Feature\(name)Testing",
            dependencies: [ribs, "TodoCore", "TodoCoreTesting", .target(name: interface)] + otherInterfaces,
            path: "\(path)/Testing"
        ),
        .testTarget(
            name: "Feature\(name)Tests",
            dependencies: [
                ribs, "TodoCore", "TodoCoreTesting",
                .target(name: interface), .target(name: "Feature\(name)"), .target(name: "Feature\(name)Testing"),
            ] + otherInterfaces + otherTestings,
            path: "\(path)/Tests"
        ),
    ]
}

let features = ["LoggedOut", "LoggedIn", "TodoList", "TodoDetail"]
let featureTargets =
    feature("LoggedOut")
    + feature("LoggedIn", interfaces: ["TodoList", "TodoDetail"])
    + feature("TodoList")
    + feature("TodoDetail")

/// 플랫폼(Tuist 등)이 모듈별로 받을 수 있도록 테스트가 아닌 타깃마다 제품을 둔다.
let libraryNames = ["NetworkInfrastructure", "TodoCore", "TodoCoreTesting", "TodoData", "TodoShellTesting", "TodoAppRoot"]
    + features.flatMap { ["Feature\($0)Interface", "Feature\($0)", "Feature\($0)Testing"] }

let package = Package(
    name: "TodoModularShared",
    platforms: [.macOS(.v14), .iOS(.v17)],
    products: libraryNames.map { .library(name: $0, targets: [$0]) },
    dependencies: [
        .package(name: "RIBs", path: "../../.."),
    ],
    targets: [
        // 기술 Infrastructure(ADR-0048). 플랫폼이 구현하는 HTTP 전송 프로토콜과 공용 HTTP 부품.
        .target(
            name: "NetworkInfrastructure",
            dependencies: [.product(name: "RIBsChannel", package: "RIBs")],
            path: "Core/Infrastructure/Network/Sources"
        ),
        .testTarget(
            name: "NetworkInfrastructureTests",
            dependencies: ["NetworkInfrastructure", "TodoCoreTesting", "TodoShellTesting"],
            path: "Core/Infrastructure/Network/Tests"
        ),
        .target(name: "TodoCore", dependencies: [ribs], path: "Core/Sources"),
        .target(name: "TodoCoreTesting", dependencies: [ribs, "TodoCore"], path: "Core/Testing"),
        .testTarget(name: "TodoCoreTests", dependencies: ["TodoCore", "TodoCoreTesting"], path: "Core/Tests"),
        // 데이터 계층(ADR-0032). 이 타깃만 FoundationEssentials를 쓴다. 피처는 TodoCore의 `TodoRepository`만 안다.
        .target(
            name: "TodoData",
            dependencies: ["TodoCore", "NetworkInfrastructure"],
            path: "Data/Sources"
        ),
        // bridge-gen --swift-testing-out이 만든 셸 기능 기록기(ADR-0044). 생성 파일이 계약 파일의 import를 그대로 가져와 피처 Interface도 잇는다.
        .target(
            name: "TodoShellTesting",
            dependencies: ["TodoCore", "TodoData", "NetworkInfrastructure", .product(name: "RIBsChannel", package: "RIBs")]
                + features.map { Target.Dependency.target(name: "Feature\($0)Interface") },
            path: "Data/Testing"
        ),
        // 채널 render 비용 측정(docs/building.md). 코덱은 bridge-gen 생성물을 Bench/Generated에 둔다(CI가 --check).
        .executableTarget(
            name: "TodoChannelBench",
            dependencies: ["TodoCore", "TodoData", "NetworkInfrastructure", .product(name: "RIBsChannel", package: "RIBs")]
                + features.map { Target.Dependency.target(name: "Feature\($0)Interface") },
            path: "Bench"
        ),
        .testTarget(
            name: "TodoDataTests",
            dependencies: ["TodoCore", "TodoCoreTesting", "TodoData", "NetworkInfrastructure", "TodoShellTesting"],
            path: "Data/Tests"
        ),
        .target(
            name: "TodoAppRoot",
            dependencies: [ribs, "TodoCore", "TodoData", "NetworkInfrastructure"] + features.flatMap {
                [Target.Dependency.target(name: "Feature\($0)Interface"), .target(name: "Feature\($0)")]
            },
            path: "App/Sources"
        ),
        .testTarget(
            name: "TodoAppRootTests",
            dependencies: [ribs, "TodoCore", "TodoCoreTesting", "TodoData", "NetworkInfrastructure", "TodoShellTesting", "TodoAppRoot"] + features.flatMap {
                [Target.Dependency.target(name: "Feature\($0)Interface"), .target(name: "Feature\($0)Testing")]
            },
            path: "App/Tests"
        ),
    ] + featureTargets,
    swiftLanguageModes: [.v6]
)
