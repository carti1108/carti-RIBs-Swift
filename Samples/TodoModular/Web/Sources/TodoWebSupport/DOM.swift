import JavaScriptKit

/// 요소 하나를 만든다. 피처 데모가 부모에게 갈 이벤트를 보여 줄 때 쓴다.
@MainActor
public enum DOMBuilder {
    public static func element(_ tag: String, id: String, text: String? = nil) -> JSObject {
        let node = JSObject.global.document.object!.createElement!(tag).object!
        node.id = .string(id)
        if let text { node.textContent = .string(text) }
        return node
    }
}
