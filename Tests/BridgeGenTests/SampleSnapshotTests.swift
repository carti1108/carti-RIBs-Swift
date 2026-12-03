#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif
import BridgeGenCore
import Testing

/// `Tests/BridgeGenFixtures`의 계약에서 만든 생성물이 체크인된 파일과 같은지 확인한다.
/// 생성기를 고쳐 출력이 바뀌면 아래 명령으로 다시 만든다.
///
///     swift run bridge-gen --features-dir Tests/BridgeGenFixtures --module-prefix BridgeGen \
///       --swift-out Tests/BridgeGenRoundTripTests/Generated/BridgeCodec.swift \
///       --ts-out Tests/BridgeGenFixtures/Snapshots/view-state.ts \
///       --kotlin-out Tests/BridgeGenFixtures/Snapshots/BridgeModels.kt \
///       --kotlin-package com.carti.ribs.bridgegen.sample \
///       --schema-out Tests/BridgeGenFixtures/Snapshots/schema.json \
///       --swift-testing-out Tests/BridgeGenRoundTripTests/Generated/ShellRecorders.swift
struct SampleSnapshotTests {
    private static let testsDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private func read(_ relativePath: String) throws -> String {
        try String(contentsOf: Self.testsDir.appendingPathComponent(relativePath), encoding: .utf8)
    }

    private func schema() throws -> BridgeSchema {
        try ContractParser.parseSchema(
            features: [
                FeatureInput(
                    featureName: "Sample",
                    interfaceModule: "BridgeGenSampleInterface",
                    interfaceSource: try read("BridgeGenFixtures/Sample/Interface/SampleInterface.swift")
                ),
            ],
            modelSources: []
        )
    }

    @Test func 지원타입을모두담은계약이있을때_Swift코덱을생성하면_체크인된생성물과같은지() throws {
        // given
        let expected = try read("BridgeGenRoundTripTests/Generated/BridgeCodec.swift")

        // when
        let generated = SwiftChannelGenerator.generate(schema: try schema())

        // then
        #expect(generated == expected)
    }

    @Test func 셸기능이있는계약일때_기록기를생성하면_체크인된생성물과같은지() throws {
        // given
        let expected = try read("BridgeGenRoundTripTests/Generated/ShellRecorders.swift")

        // when
        let generated = SwiftRecorderGenerator.generate(schema: try schema())

        // then
        #expect(generated == expected)
    }

    @Test func 지원타입을모두담은계약이있을때_TS타입을생성하면_체크인된스냅숏과같은지() throws {
        // given
        let expected = try read("BridgeGenFixtures/Snapshots/view-state.ts")

        // when
        let generated = TypeScriptGenerator.generate(schema: try schema())

        // then
        #expect(generated == expected)
    }

    @Test func 지원타입을모두담은계약이있을때_Kotlin모델을생성하면_체크인된스냅숏과같은지() throws {
        // given
        let expected = try read("BridgeGenFixtures/Snapshots/BridgeModels.kt")

        // when
        let generated = KotlinGenerator.generate(schema: try schema(), packageName: "com.carti.ribs.bridgegen.sample")

        // then
        #expect(generated == expected)
    }

    @Test func 지원타입을모두담은계약이있을때_스키마JSON을생성하면_체크인된스냅숏과같은지() throws {
        // given
        let expected = try read("BridgeGenFixtures/Snapshots/schema.json")

        // when
        let generated = SchemaJSONGenerator.generate(schema: try schema())

        // then
        #expect(generated == expected)
    }

    /// 셸 기능이 쓰는 타입(`SampleShellError`)은 화면 계약 밖이어도 생성 대상이다(#45).
    @Test func 화면계약이나셸기능이닿지않는타입이있을때_스키마를만들면_그타입은생성대상에서빠지는지() throws {
        // when
        let names = try schema().orderedTypeNames

        // then
        #expect(!names.contains("SampleClock"))
        #expect(Set(names) == ["Tag", "Priority", "Channel", "Mood", "Badge", "Page", "Expr", "Folder", "FetchError", "FetchResult", "SaveResult", "SampleShellError"])
    }
}
