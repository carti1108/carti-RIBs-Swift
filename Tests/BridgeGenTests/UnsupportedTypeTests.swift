import BridgeGenCore
import Testing

/// 화면 계약이 닿는 타입 중 경계를 건널 수 없는 것을 이유와 함께 거절하는지 확인한다(#42).
struct UnsupportedTypeTests {
    private func parse(stateField: String) throws -> BridgeSchema {
        try ContractParser.parseSchema(
            features: [
                FeatureInput(
                    featureName: "Probe",
                    interfaceModule: "FeatureProbeInterface",
                    interfaceSource: """
                    public struct ProbeViewState { public var field: \(stateField) }
                    public enum ProbeViewAction { case tapped }
                    """
                ),
            ],
            modelSources: []
        )
    }

    @Test(arguments: [
        ("(Int, Int)", "튜플"),
        ("() -> Void", "클로저"),
        ("any Error", "프로토콜"),
    ])
    func 경계를건널수없는타입이상태에있을때_스키마를만들면_이유를담은오류를내는지(typeName: String, reason: String) {
        // when
        let error = #expect(throws: BridgeGenError.self) { try parse(stateField: typeName) }

        // then
        #expect(error?.description.contains(reason) == true)
    }

    @Test func 컬렉션키의딕셔너리가상태에있을때_스키마를만들면_키타입오류를내는지() {
        // when / then
        #expect(throws: BridgeGenError.unsupportedDictionaryKey(context: "ProbeViewState.field", keyType: "[Int]")) {
            try parse(stateField: "[[Int]: String]")
        }
    }

    @Test func raw값이리터럴이아닌enum이상태에있을때_스키마를만들면_raw값오류를내는지() {
        // given
        let interface = """
        public enum Level: Int { case low = 1 + 1 }
        public struct ProbeViewState { public var level: Level }
        public enum ProbeViewAction { case tapped }
        """

        // when / then
        #expect(throws: BridgeGenError.unsupportedRawValue(context: "Level.low", rawValue: "1 + 1")) {
            try ContractParser.parseSchema(
                features: [FeatureInput(featureName: "Probe", interfaceModule: "FeatureProbeInterface", interfaceSource: interface)],
                modelSources: []
            )
        }
    }
}
