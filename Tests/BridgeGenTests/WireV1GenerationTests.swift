import BridgeGenCore
import Testing

/// wire v1 타입 규칙(#43)이 세 언어 생성물에 반영되는지 확인한다. 값 왕복은 `BridgeGenRoundTripTests`가 본다.
struct WireV1GenerationTests {
    private func schema(state: String, models: String = "", typeMap: [String: TypeMapping] = [:]) throws -> BridgeSchema {
        try ContractParser.parseSchema(
            features: [
                FeatureInput(
                    featureName: "Probe",
                    interfaceModule: "FeatureProbeInterface",
                    interfaceSource: """
                    public struct ProbeViewState { \(state) }
                    public enum ProbeViewAction { case tapped }
                    """
                ),
            ],
            modelSources: [models],
            typeMap: typeMap
        )
    }

    @Test func Int64필드가있을때_TS를생성하면_브랜드문자열타입을쓰는지() throws {
        // given
        let schema = try schema(state: "public var id: Int64; public var total: UInt64")

        // when
        let ts = TypeScriptGenerator.generate(schema: schema)

        // then
        #expect(ts.contains(#"export type Int64 = string & { readonly __brand: "Int64" };"#))
        #expect(ts.contains(#"export type UInt64 = string & { readonly __brand: "UInt64" };"#))
        #expect(ts.contains("  id: Int64;"))
        #expect(ts.contains("  total: UInt64;"))
    }

    @Test func Int64필드가없을때_TS를생성하면_브랜드타입을넣지않는지() throws {
        // given
        let schema = try schema(state: "public var count: Int")

        // when
        let ts = TypeScriptGenerator.generate(schema: schema)

        // then
        #expect(!ts.contains("__brand"))
    }

    @Test func 키종류가다른딕셔너리가있을때_생성하면_키마다wire모양을고르는지() throws {
        // given
        let schema = try schema(
            state: "public var byName: [String: Int]; public var byKind: [Kind: Int]; public var byLevel: [Level: Int]; public var byId: [Int: String]",
            models: "public enum Kind: String { case a, b }\npublic enum Level: Int { case low, high }"
        )

        // when
        let ts = TypeScriptGenerator.generate(schema: schema)
        let kotlin = KotlinGenerator.generate(schema: schema, packageName: "probe")

        // then
        #expect(ts.contains("  byName: Record<string, number>;"))
        #expect(ts.contains("  byKind: Partial<Record<Kind, number>>;"))
        #expect(ts.contains("  byLevel: { key: Level; value: number }[];"))
        #expect(ts.contains("  byId: { key: number; value: string }[];"))
        #expect(kotlin.contains("val byKind: Map<Kind, Int>"))
        #expect(kotlin.contains("val byId: Map<Int, String>"))
    }

    @Test func 매핑JSON이있을때_파싱하면_언어별변환을읽는지() throws {
        // given
        let json = #"""
        {"types": {"Money": {"wire": "string", "swift": {"encode": "$0.text", "decode": "Money(text: $0)"},
          "ts": "MoneyText", "kotlin": {"type": "java.math.BigDecimal", "encode": "$0.toPlainString()", "decode": "java.math.BigDecimal($0)"}}}}
        """#

        // when
        let map = try TypeMap.parse(json)

        // then
        #expect(map["Money"] == TypeMapping(
            swiftType: "Money",
            wire: .string,
            swiftEncode: "$0.text",
            swiftDecode: "Money(text: $0)",
            tsType: "MoneyText",
            kotlinType: "java.math.BigDecimal",
            kotlinEncode: "$0.toPlainString()",
            kotlinDecode: "java.math.BigDecimal($0)"
        ))
    }

    @Test(arguments: [
        (#"[]"#, TypeMapError.invalidJSON),
        (#"{"types": {"Money": {"wire": "date", "swift": {"encode": "$0", "decode": "$0"}}}}"#, .invalidEntry(type: "Money", reason: "wire는 string·number·bool 중 하나여야 합니다.")),
        (#"{"types": {"Money": {"wire": "string"}}}"#, .invalidEntry(type: "Money", reason: "swift.encode·swift.decode 문자열이 필요합니다.")),
        (#"{"types": {"Money": {"wire": "string", "swift": {"encode": "$0", "decode": "$0"}, "kotlin": {"type": "X"}}}}"#, .invalidEntry(type: "Money", reason: "kotlin은 type·encode·decode 문자열을 가진 객체여야 합니다.")),
    ])
    func 잘못된매핑JSON일때_파싱하면_이유를담은오류인지(json: String, expected: TypeMapError) {
        // when / then
        #expect(throws: expected) {
            try TypeMap.parse(json)
        }
    }

    @Test func 매핑이있는타입이상태에있을때_생성하면_언어별변환식을쓰는지() throws {
        // given
        let mapping = TypeMapping(
            swiftType: "Money", wire: .string, swiftEncode: "$0.text", swiftDecode: "Money(text: $0)",
            tsType: "MoneyText", kotlinType: "java.math.BigDecimal",
            kotlinEncode: "$0.toPlainString()", kotlinDecode: "java.math.BigDecimal($0)"
        )
        let schema = try schema(state: "public var price: Money", typeMap: ["Money": mapping])

        // when
        let swift = SwiftChannelGenerator.generate(schema: schema)
        let ts = TypeScriptGenerator.generate(schema: schema)
        let kotlin = KotlinGenerator.generate(schema: schema, packageName: "probe")

        // then
        #expect(schema.typeMappings == ["Money": mapping])
        #expect(swift.contains(#""price": .string((value.price).text)"#))
        #expect(swift.contains(#"try bridgeMapped(Money(text: (try (try bridgeField(map, "price")).bridgeString())), "Money")"#))
        #expect(ts.contains("  price: MoneyText;"))
        #expect(kotlin.contains("val price: java.math.BigDecimal"))
        #expect(kotlin.contains("(price).toPlainString()"))
    }

    @Test func 언어별매핑이없는타입일때_생성하면_wire타입을그대로쓰는지() throws {
        // given
        let mapping = TypeMapping(swiftType: "Money", wire: .number, swiftEncode: "$0.amount", swiftDecode: "Money(amount: $0)")
        let schema = try schema(state: "public var price: Money", typeMap: ["Money": mapping])

        // when
        let ts = TypeScriptGenerator.generate(schema: schema)
        let kotlin = KotlinGenerator.generate(schema: schema, packageName: "probe")

        // then
        #expect(ts.contains("  price: number;"))
        #expect(kotlin.contains("val price: Double"))
    }

    @Test func 매핑도선언도없는타입일때_스키마를만들면_정의를찾을수없다는오류인지() {
        // when / then
        #expect(throws: BridgeGenError.unresolvedType(context: "Probe.price", typeName: "Money")) {
            try schema(state: "public var price: Money")
        }
    }
}
