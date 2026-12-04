import Testing
@testable import RIBs

private enum PanelSlot: String {
    case main
}

/// 슬롯 계약을 따르는 가짜 뷰. 받은 호출을 모은다.
@MainActor
private final class FakePanelView: SlotViewContract {
    var onAction: (@MainActor (String) -> Void)?
    var rendered: [Int] = []
    var shown: [(any ViewControllable, PanelSlot)] = []

    func render(_ state: Int) { rendered.append(state) }
    func show(_ child: any ViewControllable, in slot: PanelSlot) { shown.append((child, slot)) }
    func hide(_ child: any ViewControllable) {}
}

private typealias PanelViewContract = SlotViewContract<Int, String, PanelSlot>

@MainActor
private final class FakePanelInteractor: PresentableInteractor<any PanelViewContract> {
    var received: [String] = []

    override func didBecomeActive() {
        presenter.onAction = { [weak self] in self?.received.append($0) }
        presenter.render(1)
    }

    override func willResignActive() {
        presenter.onAction = nil
    }
}

@MainActor
struct ViewContractTests {
    @Test
    func 슬롯계약을따르는뷰가있을때_ViewableRouter에존재타입으로넘기면_viewControllable이그뷰인지() {
        // given
        let view = FakePanelView()
        let contract: any PanelViewContract = view

        // when
        let router = ViewableRouter(interactor: FakePanelInteractor(presenter: contract), viewController: contract)

        // then
        #expect(router.viewControllable === view)
    }

    @Test
    func 인터랙터가활성일때_뷰가액션을보내면_인터랙터가받고비활성이면액션받기가지워지는지() {
        // given
        let view = FakePanelView()
        let interactor = FakePanelInteractor(presenter: view)
        interactor.activate()

        // when
        view.onAction?("tap")
        interactor.deactivate()

        // then
        #expect(interactor.received == ["tap"])
        #expect(view.rendered == [1])
        #expect(view.onAction == nil)
    }
}
