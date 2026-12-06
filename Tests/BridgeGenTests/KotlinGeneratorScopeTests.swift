import BridgeGenCore
import Testing

/// Kotlin 생성물이 Kotlin 문법·이름 규칙에 맞는지 확인한다(셸 기능 여럿, case 이름과 같은 타입 이름).
struct KotlinGeneratorScopeTests {
    private let package = "com.example.bridge"

    private func schema(feature: String, model: String = "") throws -> BridgeSchema {
        try ContractParser.parseSchema(
            features: [FeatureInput(featureName: "Shelf", interfaceModule: "FeatureShelfInterface", interfaceSource: feature)],
            modelSources: model.isEmpty ? [] : [model]
        )
    }

    @Test func 셸기능이둘일때_Kotlin스토어를만들면_포트when의else가맨끝에한번만있는지() throws {
        // given
        let model = """
        public enum ClipError: ShellCallError { case denied, cancelled
            public static func transport(_ message: String) -> ClipError { .denied } }
        @MainActor public protocol Clipboard: ShellProvided {
            func copy(_ text: String) async throws(ClipError)
        }
        @MainActor public protocol Pasteboard: ShellProvided {
            func paste() async throws(ClipError) -> String
        }
        """
        let feature = """
        public struct ShelfViewState { public var title: String }
        public enum ShelfViewAction { case close }
        """

        // when
        let kotlin = KotlinGenerator.generate(schema: try schema(feature: feature, model: model), packageName: package)

        // then
        let lines = kotlin.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        let portElse = lines.indices.filter { lines[$0] == "            else -> return false" }
        let lastPort = try #require(lines.lastIndex(of: "            \"Pasteboard\" -> {"))
        #expect(portElse.count == 1)
        #expect(portElse.first.map { $0 > lastPort } == true)
    }

    @Test func case이름이계약타입이름과같을때_Kotlin을만들면_그타입을패키지이름으로가리키는지() throws {
        // given
        let feature = """
        public struct Detail { public var body: String }
        public struct ShelfViewState { public var lines: [Line]
            public enum Line { case detail(detail: Detail), details(items: [Detail]), title(text: String) } }
        public enum ShelfViewAction { case open(detail: Detail?) }
        """

        // when
        let kotlin = KotlinGenerator.generate(schema: try schema(feature: feature), packageName: package)

        // then
        #expect(kotlin.contains("    data class Detail(\n        val detail: com.example.bridge.Detail\n    ) : ShelfViewStateLine {"))
        #expect(kotlin.contains("\"detail\" -> Detail(detail = com.example.bridge.Detail.fromJson(json.opt(\"detail\") as JSONObject))"))
        #expect(kotlin.contains("val items: List<com.example.bridge.Detail>"))
        #expect(kotlin.contains("val detail: Detail?\n    ) : ShelfViewAction {"))
    }

    @Test func case이름이Kotlin기본타입이름과같을때_Kotlin을만들면_기본타입을전체이름으로가리키는지() throws {
        // given
        let feature = """
        public struct ShelfViewState { public var rows: [Row]
            public enum Row { case list(items: [String]), int(value: Int), flag(on: Bool) } }
        public enum ShelfViewAction { case close }
        """

        // when
        let kotlin = KotlinGenerator.generate(schema: try schema(feature: feature), packageName: package)

        // then
        #expect(kotlin.contains("    data class List(\n        val items: kotlin.collections.List<String>\n    ) : ShelfViewStateRow {"))
        #expect(kotlin.contains("\"list\" -> List(items = (json.opt(\"items\") as JSONArray).let { a0 -> kotlin.collections.List(a0.length()) { i0 -> (a0.get(i0) as String) } })"))
        #expect(kotlin.contains("    data class Int(\n        val value: kotlin.Int\n    ) : ShelfViewStateRow {"))
        #expect(kotlin.contains("\"int\" -> Int(value = bridgeInteger(json.opt(\"value\"), kotlin.Int.MIN_VALUE.toLong(), kotlin.Int.MAX_VALUE.toLong()).toInt())"))
        #expect(kotlin.contains("        val on: Boolean\n    ) : ShelfViewStateRow {"))
    }
}
