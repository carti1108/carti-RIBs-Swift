import BridgeGenCore
import Testing

/// 화면 계약이 닿는 타입만 파싱하는지 확인한다(#42).
struct LazyParsingTests {
    private let interface = """
    public struct ProfileViewState: Equatable, Sendable {
        public var name: String
        public var badge: Badge?
    }
    public enum ProfileViewAction: Equatable, Sendable {
        case renameTapped(name: String)
    }
    """

    private func parse(models: [String]) throws -> BridgeSchema {
        try ContractParser.parseSchema(
            features: [
                FeatureInput(featureName: "Profile", interfaceModule: "FeatureProfileInterface", interfaceSource: interface),
            ],
            modelSources: models
        )
    }

    @Test func 화면계약이닿지않는타입에클로저와딕셔너리필드가있을때_스키마를만들면_오류없이생성하는지() throws {
        // given
        let models = [
            """
            public struct Badge: Equatable, Sendable {
                public var title: String
            }
            public struct DeviceTime: Sendable {
                public let now: @Sendable () -> Date
            }
            public enum ViewJSON: Sendable {
                case object([String: ViewJSON])
                case pair((Int, Int))
            }
            """,
        ]

        // when
        let schema = try parse(models: models)

        // then
        #expect(schema.orderedTypeNames == ["Badge"])
    }

    @Test func 화면계약이닿는타입에클로저필드가있을때_스키마를만들면_타입경로를담은오류를내는지() {
        // given
        let models = [
            """
            public struct Badge: Equatable, Sendable {
                public var onTap: () -> Void
            }
            """,
        ]

        // when / then
        #expect(throws: BridgeGenError.unsupportedType(context: "Badge.onTap", typeName: "() -> Void")) {
            try parse(models: models)
        }
    }

    @Test func 화면계약이닿지않는타입이정의되지않은타입을쓸때_스키마를만들면_오류없이생성하는지() throws {
        // given
        let models = [
            """
            public struct Badge: Equatable, Sendable {
                public var title: String
            }
            public struct Unrelated: Sendable {
                public var clock: SomeUnknownClock
            }
            """,
        ]

        // when
        let schema = try parse(models: models)

        // then
        #expect(schema.namedTypes["Unrelated"] == nil)
    }
}
