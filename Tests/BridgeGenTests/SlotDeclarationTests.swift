import BridgeGenCore
import Testing

/// 피처 Interface의 `<Feature>Slot` 선언을 자식 슬롯 이름으로 읽는지 확인한다(#46).
struct SlotDeclarationTests {
    private func schema(_ slotDeclaration: String) throws -> BridgeSchema {
        let interface = """
        public struct ShelfViewState { public var title: String }
        public enum ShelfViewAction { case close }
        \(slotDeclaration)
        """
        return try ContractParser.parseSchema(
            features: [FeatureInput(featureName: "Shelf", interfaceModule: "FeatureShelfInterface", interfaceSource: interface)],
            modelSources: []
        )
    }

    @Test func 슬롯enum이선언된계약일때_스키마를만들면_case순서대로슬롯이름을담는지() throws {
        // given
        let declaration = "public enum ShelfSlot: String, CaseIterable { case main, side = \"aside\" }"

        // when
        let feature = try schema(declaration).features[0]

        // then
        #expect(feature.slots == ["main", "aside"])
    }

    @Test func 슬롯enum이없는계약일때_스키마를만들면_슬롯이비어있는지() throws {
        // given
        let declaration = ""

        // when
        let feature = try schema(declaration).features[0]

        // then
        #expect(feature.slots.isEmpty)
    }

    @Test(arguments: [
        "public enum ShelfSlot { case main(Int) }",
        "public enum ShelfSlot: Int { case main, side }",
        "public enum ShelfSlot: String { case main, side = \"main\" }",
    ])
    func 슬롯으로쓸수없는enum일때_스키마를만들면_슬롯오류인지(declaration: String) {
        // when / then
        #expect(throws: BridgeGenError.self) {
            try schema(declaration)
        }
        do {
            _ = try schema(declaration)
        } catch let error as BridgeGenError {
            guard case .invalidSlot(feature: "Shelf", reason: _) = error else {
                Issue.record("unexpected error \(error)")
                return
            }
        } catch {
            Issue.record("unexpected error \(error)")
        }
    }
}
