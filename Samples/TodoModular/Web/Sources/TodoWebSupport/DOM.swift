import JavaScriptKit
import RIBs

/// DOM 요소 하나로 그려지는 RIB 뷰. 부모 화면은 공유 코드가 넘긴 `any ViewControllable`을 이 타입으로 바꿔 붙인다.
@MainActor
public protocol DOMScreen: ViewControllable {
    var element: JSObject { get }
}

/// 화면 자리(빈 요소)를 만든다. 안쪽은 JS 뷰가 그린다. `WebScreen`(new-rib 템플릿)과 데모 표시가 쓴다.
@MainActor
public enum DOMBuilder {
    public static func element(_ tag: String, id: String, text: String? = nil) -> JSObject {
        let node = JSObject.global.document.object!.createElement!(tag).object!
        node.id = .string(id)
        if let text { node.textContent = .string(text) }
        return node
    }
}
