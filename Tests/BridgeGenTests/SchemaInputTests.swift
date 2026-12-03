#if canImport(FoundationEssentials)
import FoundationEssentials
#else
import Foundation
#endif
import BridgeGenCore
import Testing

/// 스키마 JSON만으로 셸 생성물을 만드는지 확인한다(`--schema-in`, #51).
struct SchemaInputTests {
    private static let testsDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent()
        .deletingLastPathComponent()

    private func read(_ relativePath: String) throws -> String {
        try String(contentsOf: Self.testsDir.appendingPathComponent(relativePath), encoding: .utf8)
    }

    private func snapshotSchema() throws -> BridgeSchema {
        try SchemaInput.read(try read("BridgeGenFixtures/Snapshots/schema.json"))
    }

    /// 상태 필드 하나, 액션 하나인 피처. `extra`는 `features[0]` 안에 덧붙일 필드다.
    private func minimalSchema(version: Int = 3, feature extra: String = "", action: String, types: String = "") -> String {
        """
        {
          "version": \(version),
          "features": [
            { "name": "Shelf", "stateType": "ShelfViewState", "actionType": "ShelfViewAction", "slots": [],
              "stateFields": [{ "name": "title", "type": { "primitive": "string" } }],
              "actions": [\(action)]\(extra) }
          ],
          "types": [\(types)]
        }
        """
    }

    @Test func 스냅숏스키마가있을때_TS타입을만들면_Swift소스로만든스냅숏과같은지() throws {
        // given
        let expected = try read("BridgeGenFixtures/Snapshots/view-state.ts")

        // when
        let generated = TypeScriptGenerator.generate(schema: try snapshotSchema())

        // then
        #expect(generated == expected)
    }

    @Test func 스냅숏스키마가있을때_Kotlin모델을만들면_Swift소스로만든스냅숏과같은지() throws {
        // given
        let expected = try read("BridgeGenFixtures/Snapshots/BridgeModels.kt")

        // when
        let generated = KotlinGenerator.generate(schema: try snapshotSchema(), packageName: "com.carti.ribs.bridgegen.sample")

        // then
        #expect(generated == expected)
    }

    @Test func 스냅숏스키마가있을때_다시스키마JSON으로쓰면_원래와같은지() throws {
        // given
        let expected = try read("BridgeGenFixtures/Snapshots/schema.json")

        // when
        let generated = SchemaJSONGenerator.generate(schema: try snapshotSchema())

        // then
        #expect(generated == expected)
    }

    /// Kotlin 코어 스키마에는 Swift 모듈과 인자 label이 없다(KMP ADR-0020).
    @Test func 모듈과label이없는스키마일때_읽으면_빈모듈과이름을label로쓰는지() throws {
        // given
        let text = minimalSchema(action: """
        { "name": "rename", "params": [{ "name": "value", "type": { "primitive": "string" } }] }
        """)

        // when
        let feature = try SchemaInput.read(text).features[0]

        // then
        #expect(feature.interfaceModule == "")
        #expect(feature.actions[0].params == [EnumParam(label: "value", name: "value", type: .primitive(.string))])
    }

    @Test(arguments: [2, 4])
    func 모르는version일때_읽으면_버전오류인지(version: Int) {
        // given
        let text = minimalSchema(version: version, action: #"{ "name": "close", "params": [] }"#)

        // when / then
        #expect(throws: SchemaInputError.unsupportedVersion(version)) {
            try SchemaInput.read(text)
        }
    }

    @Test func 모르는기본형이있을때_읽으면_어느자리인지담은오류인지() {
        // given
        let text = minimalSchema(action: """
        { "name": "pick", "params": [{ "name": "at", "type": { "primitive": "date" } }] }
        """)

        // when / then
        #expect(throws: SchemaInputError.invalid(path: "features[0].actions[0].params[0].type", reason: "모르는 기본형 'date'")) {
            try SchemaInput.read(text)
        }
    }

    @Test func 선언하지않은이름있는타입을쓸때_읽으면_오류인지() {
        // given
        let text = minimalSchema(action: """
        { "name": "pick", "params": [{ "name": "tag", "type": { "named": "Tag" } }] }
        """)

        // when / then
        #expect(throws: SchemaInputError.invalid(path: "features[0].actions[0].params[0].type", reason: "types에 없는 타입 'Tag'")) {
            try SchemaInput.read(text)
        }
    }

    @Test func 셸기능오류타입이struct일때_읽으면_어느자리인지담은오류인지() {
        // given
        let text = minimalSchema(
            action: #"{ "name": "close", "params": [] }"#,
            types: #"{ "name": "ClipError", "kind": "struct", "fields": [] }"#
        ).replacingOccurrences(of: "\n}", with: """
        ,
          "shellCapabilities": [
            { "name": "Clipboard", "methods": [{ "name": "read", "params": [], "returnType": null, "errorType": "ClipError" }] }
          ]
        }
        """)

        // when / then
        #expect(throws: SchemaInputError.invalid(path: "shellCapabilities[0].methods[0].errorType", reason: "'ClipError'이 types의 enum이 아닙니다")) {
            try SchemaInput.read(text)
        }
    }

    @Test func 매핑타입이있을때_typeMap을함께주면_그항목을쓰는지() throws {
        // given
        let text = minimalSchema(action: """
        { "name": "pay", "params": [{ "name": "amount", "type": { "mapped": "Money" } }] }
        """)
        let money = TypeMapping(swiftType: "Money", wire: .string, swiftEncode: "$0.text", swiftDecode: "Money(text: $0)", tsType: "string")

        // when
        let schema = try SchemaInput.read(text, typeMap: ["Money": money, "Unused": money])

        // then
        #expect(schema.typeMappings == ["Money": money])
    }

    @Test func 매핑타입이있을때_typeMap에없으면_오류인지() {
        // given
        let text = minimalSchema(action: """
        { "name": "pay", "params": [{ "name": "amount", "type": { "mapped": "Money" } }] }
        """)

        // when / then
        #expect(throws: SchemaInputError.invalid(path: "features[0].actions[0].params[0].type", reason: "--type-map에 없는 타입 'Money'")) {
            try SchemaInput.read(text)
        }
    }

    @Test func slots가없는스키마일때_읽으면_오류인지() {
        // given
        let text = """
        { "version": 3, "features": [{ "name": "Shelf", "stateType": "S", "actionType": "A",
          "hasChildSlots": false, "stateFields": [], "actions": [] }], "types": [] }
        """

        // when / then
        #expect(throws: SchemaInputError.invalid(path: "features[0].slots", reason: "문자열 배열이 필요합니다")) {
            try SchemaInput.read(text)
        }
    }

    @Test func JSON이아닐때_읽으면_JSON오류인지() {
        // when / then
        #expect(throws: SchemaInputError.invalidJSON) {
            try SchemaInput.read("{ version: 3 }")
        }
    }
}
