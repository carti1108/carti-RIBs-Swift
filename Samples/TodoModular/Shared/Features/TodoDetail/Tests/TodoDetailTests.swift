import FeatureTodoDetailInterface
import FeatureTodoDetailTesting
import PresentationCommonTesting
import RIBs
import Testing
import TodoDomain
import TodoTesting

@testable import FeatureTodoDetail

@MainActor
final class TodoDetailTests {
    private let repository = FakeTodoRepository()
    private let views = FakeTodoDetailViewFactory()
    private let listener = FakeTodoDetailListener()
    private let parent = TestParentRouter()
    private let builder: TodoDetailBuilder

    init() {
        builder = TodoDetailBuilder(dependency: FakeTodoDetailDependency(repository: repository), viewFactory: views)
    }

    private func open(_ id: Int64) throws -> any TodoDetailRouting {
        let router = try #require(builder.build(listener: listener, todoID: id))
        parent.attach(router)
        return router
    }

    @Test func 없는id일때_만들면_nil이고뷰도만들지않는지() {
        // when / then
        #expect(builder.build(listener: listener, todoID: 99) == nil)
        #expect(views.views.isEmpty)
    }

    @Test func 있는id일때_열면_할일을그리고id를기억하는지() throws {
        // given / when
        let router = try open(2)

        // then
        #expect(router.todoID == 2)
        #expect(views.views.last?.states == [TodoDetailViewState(title: "RIB 문서 읽기", isDone: false)])
        parent.detach(router)
    }

    @Test func 열려있을때_완료를누르면_저장소와뷰가바뀌는지() throws {
        // given
        let router = try open(1)

        // when
        views.views.last?.listener?.handle(.toggleDoneTapped)

        // then
        #expect(repository.doneTodoIDs == [1])
        #expect(views.views.last?.state?.isDone == true)
        parent.detach(router)
    }

    /// 클립보드 쓰기는 뷰가 하고 결과만 액션으로 알린다(#31).
    @Test func 열려있을때_복사결과를받으면_결과문구를보이는지() throws {
        // given
        let router = try open(1)
        let view = try #require(views.views.last)

        // when
        view.listener?.handle(.titleCopied(succeeded: true))

        // then
        #expect(view.state == TodoDetailViewState(title: "우유 사기", isDone: false, notice: "제목을 복사했습니다"))

        // when
        view.listener?.handle(.titleCopied(succeeded: false))

        // then
        #expect(view.state?.notice == "제목을 복사하지 못했습니다")
        parent.detach(router)
    }

    @Test func 복사문구가있을때_완료를누르면_문구를지우는지() throws {
        // given
        let router = try open(1)
        let view = try #require(views.views.last)
        view.listener?.handle(.titleCopied(succeeded: true))

        // when
        view.listener?.handle(.toggleDoneTapped)

        // then
        #expect(view.state == TodoDetailViewState(title: "우유 사기", isDone: true))
        parent.detach(router)
    }

    @Test func 열려있을때_뒤로를누르면_리스너에알리는지() throws {
        // given
        let router = try open(1)

        // when
        views.views.last?.listener?.handle(.backTapped)

        // then
        #expect(listener.closeRequests == 1)
        parent.detach(router)
    }
}
