import BridgeGenCore
import Testing

/// ADR-0040의 타입 규칙(`kind` 이름, 중립 이름, 제네릭 특수화 하나, 재귀)을 확인한다(#55).
struct WireTypeRulesTests {
    private func parse(_ interface: String) throws -> BridgeSchema {
        try ContractParser.parseSchema(
            features: [FeatureInput(featureName: "Probe", interfaceModule: "FeatureProbeInterface", interfaceSource: interface)],
            modelSources: []
        )
    }

    @Test func 제네릭타입을인자하나로쓸때_스키마를만들면_원래이름에인자를채운필드인지() throws {
        // given
        let interface = """
        public struct Tag { public var name: String }
        public struct Page<Item> { public var items: [Item]; public var next: Item? }
        public struct ProbeViewState { public var page: Page<Tag>; public var again: [Page<Tag>] }
        public enum ProbeViewAction { case tapped }
        """

        // when
        let schema = try parse(interface)

        // then
        #expect(schema.features[0].stateFields.map(\.type) == [.named("Page"), .array(.named("Page"))])
        #expect(schema.namedTypes["Page"] == .struct(StructSpec(
            fullName: "Page",
            simpleName: "Page",
            fields: [
                ValueField(name: "items", type: .array(.named("Tag"))),
                ValueField(name: "next", type: .optional(.named("Tag"))),
            ],
            genericArguments: [.named("Tag")]
        )))
    }

    @Test func 제네릭타입을다른인자로두번쓸때_스키마를만들면_특수화충돌오류인지() {
        // given
        let interface = """
        public struct Page<Item> { public var items: [Item] }
        public struct ProbeViewState { public var tags: Page<String>; public var ids: Page<Int64> }
        public enum ProbeViewAction { case tapped }
        """

        // when / then
        #expect(throws: BridgeGenError.conflictingGenericArguments(context: "Probe.ids", typeName: "Page", first: "Page<String>", second: "Page<Int64>")) {
            try parse(interface)
        }
    }

    @Test func 제네릭타입을인자없이쓸때_스키마를만들면_인자누락오류인지() {
        // given
        let interface = """
        public struct Page<Item> { public var items: [Item] }
        public struct ProbeViewState { public var page: Page }
        public enum ProbeViewAction { case tapped }
        """

        // when / then
        #expect(throws: BridgeGenError.genericArgumentCount(context: "Probe.page", typeName: "Page", expected: 1, actual: 0)) {
            try parse(interface)
        }
    }

    @Test func 연관값이름이kind일때_스키마를만들면_예약이름오류인지() {
        // given
        let interface = """
        public enum Shape { case circle(kind: String) }
        public struct ProbeViewState { public var shape: Shape }
        public enum ProbeViewAction { case tapped }
        """

        // when / then
        #expect(throws: BridgeGenError.reservedName(context: "Shape.circle", name: "kind")) {
            try parse(interface)
        }
    }

    @Test func 화면액션연관값이름이kind일때_스키마를만들면_예약이름오류인지() {
        // given
        let interface = """
        public struct ProbeViewState { public var title: String }
        public enum ProbeViewAction { case select(kind: Int) }
        """

        // when / then
        #expect(throws: BridgeGenError.reservedName(context: "ProbeViewAction.select", name: "kind")) {
            try parse(interface)
        }
    }

    @Test func 자기자신을가리키는enum과struct가있을때_스키마를만들면_재귀필드를이름있는타입으로두는지() throws {
        // given
        let interface = """
        public indirect enum Expr { case number(Int32); case sum([Expr]); case negate(Expr) }
        public struct Folder { public var name: String; public var children: [Folder]; public var byName: [String: Folder] }
        public struct ProbeViewState { public var expr: Expr; public var root: Folder }
        public enum ProbeViewAction { case tapped }
        """

        // when
        let schema = try parse(interface)

        // then
        guard case .enum(let expr) = schema.namedTypes["Expr"], case .struct(let folder) = schema.namedTypes["Folder"] else {
            Issue.record("Expr·Folder가 스키마에 없다")
            return
        }
        #expect(expr.cases.map { $0.params.map(\.type) } == [[.primitive(.int32)], [.array(.named("Expr"))], [.named("Expr")]])
        #expect(folder.fields.map(\.type) == [.primitive(.string), .array(.named("Folder")), .dictionary(key: .primitive(.string), value: .named("Folder"))])
    }

    @Test(arguments: [
        (BridgePrimitive.bool, "bool"), (.int, "int32"), (.int8, "int8"), (.int16, "int16"), (.int32, "int32"),
        (.int64, "int64"), (.uint8, "uint8"), (.uint16, "uint16"), (.uint32, "uint32"), (.uint64, "uint64"),
        (.float, "float32"), (.double, "float64"), (.string, "string"), (.decimal, "decimal"),
        (.date, "timestamp-ms"), (.url, "url"), (.uuid, "uuid"), (.data, "bytes"),
    ])
    func 기본타입일때_중립이름이_ADR표와같은지(primitive: BridgePrimitive, neutral: String) {
        // when / then
        #expect(primitive.neutralName == neutral)
    }
}
