import BridgeGenCore
import Testing

/// `--schema-out`이 내는 언어 중립 스키마 JSON을 확인한다(#42).
struct SchemaJSONTests {
    @Test func 상태와액션과이름있는타입이있을때_스키마JSON을만들면_정해진순서와중립이름으로쓰는지() throws {
        // given
        let interface = """
        public enum Level: Int { case low, high = 3 }
        public struct Item { public var title: String; public var tags: Set<String>? }
        public struct ShelfViewState {
            public var items: [Item]
            public var counts: [String: Level]
        }
        public enum ShelfViewAction {
            case select(_ index: Int)
            case close
        }
        """
        let schema = try ContractParser.parseSchema(
            features: [FeatureInput(featureName: "Shelf", interfaceModule: "FeatureShelfInterface", interfaceSource: interface)],
            modelSources: []
        )
        let expected = """
        {
          "version": 2,
          "features": [
            {
              "name": "Shelf",
              "interfaceModule": "FeatureShelfInterface",
              "stateType": "ShelfViewState",
              "actionType": "ShelfViewAction",
              "hasChildSlots": false,
              "stateFields": [
                { "name": "items", "type": { "array": { "named": "Item" } } },
                { "name": "counts", "type": { "dictionary": { "key": { "primitive": "string" }, "value": { "named": "Level" } } } }
              ],
              "actions": [
                { "name": "select", "params": [{ "label": null, "name": "index", "type": { "primitive": "int32" } }] },
                { "name": "close", "params": [] }
              ]
            }
          ],
          "types": [
            {
              "name": "Item",
              "kind": "struct",
              "fields": [
                { "name": "title", "type": { "primitive": "string" } },
                { "name": "tags", "type": { "optional": { "set": { "primitive": "string" } } } }
              ]
            },
            {
              "name": "Level",
              "kind": "enum",
              "rawType": "int32",
              "cases": [
                { "name": "low", "rawValue": "0", "params": [] },
                { "name": "high", "rawValue": "3", "params": [] }
              ]
            }
          ]
        }

        """

        // when
        let json = SchemaJSONGenerator.generate(schema: schema)

        // then
        #expect(json == expected)
    }

    @Test func 문자열에따옴표와줄바꿈이있을때_스키마JSON을만들면_이스케이프하는지() throws {
        // given
        let interface = """
        public enum Mark: String { case quote = "a\\"b" }
        public struct MarkViewState { public var mark: Mark }
        public enum MarkViewAction { case tapped }
        """
        let schema = try ContractParser.parseSchema(
            features: [FeatureInput(featureName: "Mark", interfaceModule: "FeatureMarkInterface", interfaceSource: interface)],
            modelSources: []
        )

        // when
        let json = SchemaJSONGenerator.generate(schema: schema)

        // then
        #expect(json.contains(#""rawValue": "a\\\"b""#))
    }
}
