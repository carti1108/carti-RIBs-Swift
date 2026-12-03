import BridgeGenCore
import Testing

/// `ShellProvided` 프로토콜을 셸 기능으로 읽는지 확인한다(#45, ADR-0043).
struct ShellCapabilityParsingTests {
    private let feature = """
    public struct ShelfViewState { public var title: String }
    public enum ShelfViewAction { case close }
    """

    private func schema(_ model: String) throws -> BridgeSchema {
        try ContractParser.parseSchema(
            features: [FeatureInput(featureName: "Shelf", interfaceModule: "FeatureShelfInterface", interfaceSource: feature)],
            modelSources: [model]
        )
    }

    private let errorDeclaration = """
    public enum ClipError: ShellCallError { case denied, cancelled
        public static func transport(_ message: String) -> ClipError { .denied } }
    """

    @Test func ShellProvided프로토콜이있을때_스키마를만들면_메서드와오류타입을담는지() throws {
        // given
        let model = """
        import RIBsChannel
        public struct Clip { public var text: String }
        \(errorDeclaration)
        @MainActor public protocol Clipboard: ShellProvided {
            func read() async throws(ClipError) -> Clip?
            func write(_ clip: Clip, replacing old: Int) async throws(ClipError)
        }
        public protocol NotShell { func ignored() async throws(ClipError) }
        """

        // when
        let parsed = try schema(model)

        // then
        #expect(parsed.shellCapabilities == [
            ShellCapabilitySpec(name: "Clipboard", methods: [
                ShellMethodSpec(name: "read", params: [], returnType: .optional(.named("Clip")), errorType: "ClipError"),
                ShellMethodSpec(name: "write", params: [
                    EnumParam(label: nil, name: "clip", type: .named("Clip")),
                    EnumParam(label: "replacing", name: "old", type: .primitive(.int)),
                ], returnType: nil, errorType: "ClipError"),
            ]),
        ])
        #expect(parsed.orderedTypeNames == ["Clip", "ClipError"])
        #expect(!parsed.importedModules.contains("RIBsChannel"))
    }

    @Test func 오류가단순enum인셸기능이있을때_TS를만들면_kind객체꼴의Failure타입을쓰는지() throws {
        // given
        let model = """
        public struct Clip { public var text: String }
        \(errorDeclaration)
        @MainActor public protocol Clipboard: ShellProvided {
            func read() async throws(ClipError) -> Clip?
        }
        """

        // when
        let ts = TypeScriptGenerator.generate(schema: try schema(model))

        // then
        #expect(ts.contains("export type ClipError = \"denied\" | \"cancelled\";"))
        #expect(ts.contains("export type ClipErrorFailure =\n  | { kind: \"denied\" }\n  | { kind: \"cancelled\" };"))
        #expect(ts.contains("  read(): Promise<ShellResult<Clip | null, ClipErrorFailure>>;"))
        #expect(ts.contains("  Clipboard?: ClipboardShell;"))
    }

    @Test(arguments: [
        "func read() async -> String",
        "func read() async throws -> String",
        "func read() throws(ClipError) -> String",
        "func read() async throws(String) -> String",
    ])
    func 셸기능으로쓸수없는메서드일때_스키마를만들면_셸기능오류인지(method: String) {
        // given
        let model = """
        \(errorDeclaration)
        @MainActor public protocol Clipboard: ShellProvided { \(method) }
        """

        // when / then
        do {
            _ = try schema(model)
            Issue.record("expected error for \(method)")
        } catch let error as BridgeGenError {
            guard case .invalidShellCapability(name: "Clipboard", reason: _) = error else {
                Issue.record("unexpected error \(error)")
                return
            }
        } catch {
            Issue.record("unexpected error \(error)")
        }
    }
}
