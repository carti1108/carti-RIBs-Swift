import JavaScriptKit
import RIBs
import RIBsWeb

/// DOM 요소 하나로 그려지는 RIB 뷰. 부모 화면은 공유 코드가 넘긴 `any ViewControllable`을 이 타입으로 바꿔 붙인다.
@MainActor
public protocol DOMScreen: ViewControllable {
    var element: JSObject { get }
}

/// 화면 자리(빈 요소)를 만든다. 안쪽은 JS 뷰가 그린다.
@MainActor
public enum DOMBuilder {
    public static func element(_ tag: String, id: String, text: String? = nil) -> JSObject {
        let node = JSObject.global.document.object!.createElement!(tag).object!
        node.id = .string(id)
        if let text { node.textContent = .string(text) }
        return node
    }

    /// 채널 화면의 자리를 JS 호스트가 찾을 수 있게 둔다(ADR-0037, 배치는 #46 전까지 Swift 슬롯이 정한다).
    /// 호스트는 `mount`를 받으면 `[data-screen-id="<id>"]`로 요소를 찾는다. 문서 밖이면 찾을 수 없으므로
    /// 숨긴 보관 영역(`#ribsChannelParking`)에 넣어 둔다. 슬롯이 `appendChild`하면 그 자리로 옮겨진다.
    public static func prepareChannelHost(_ element: JSObject, screenId: String) {
        _ = element.setAttribute!("data-screen-id", screenId)
        guard element.isConnected.boolean != true else { return }
        _ = parking.appendChild!(element)
    }

    /// 채널 화면 안의 자식 자리(#46 전까지 Swift 슬롯이 채운다). 호스트는 `[data-slot-of="<id>"][data-slot="<name>"]`로 찾는다.
    public static func prepareChannelSlot(_ element: JSObject, screenId: String, name: String) {
        _ = element.setAttribute!("data-slot-of", screenId)
        _ = element.setAttribute!("data-slot", name)
        guard element.isConnected.boolean != true else { return }
        _ = parking.appendChild!(element)
    }

    private static var parking: JSObject {
        let document = JSObject.global.document.object!
        if let existing = document.getElementById!("ribsChannelParking").object { return existing }
        let node = element("div", id: "ribsChannelParking")
        node.hidden = .boolean(true)
        _ = document.body.object!.appendChild!(node)
        return node
    }
}

/// `WebScreenSlot`을 구독해 지금 화면의 요소만 `container` 안에 둔다.
@MainActor
public final class SlotRenderer {
    private var subscription: WebSlotSubscription?

    public init(slot: WebScreenSlot, container: JSObject) {
        subscription = slot.observe { screen in
            _ = container.replaceChildren!()
            guard let screen else { return }
            guard let domScreen = screen as? any DOMScreen else {
                preconditionFailure("\(type(of: screen)) should conform to \((any DOMScreen).self)")
            }
            _ = container.appendChild!(domScreen.element)
        }
    }

    public func stop() {
        subscription?.cancel()
        subscription = nil
    }
}
