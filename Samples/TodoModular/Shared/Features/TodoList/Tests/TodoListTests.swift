import FeatureTodoListInterface
import FeatureTodoListTesting
import PresentationCommonTesting
import RIBs
import Testing
import TimeTesting
import TodoDomain
import TodoTesting

@testable import FeatureTodoList

@MainActor
final class TodoListTests {
    private let repository = FakeTodoRepository()
    private let views = FakeTodoListViewFactory()
    private let listener = FakeTodoListListener()
    private let parent = TestParentRouter()
    private let router: any ViewableRouting

    init() async {
        let builder = TodoListBuilder(dependency: FakeTodoListDependency(repository: repository), viewFactory: views)
        router = builder.build(listener: listener)
        parent.attach(router)
        await runCurrent()
    }

    isolated deinit {
        parent.detach(router)
    }

    private var view: FakeTodoListView { views.views.last! }

    @Test func 불러온저장소일때_붙이면_목록을행으로그리는지() {
        // when / then
        #expect(view.state == TodoListViewState(todos: Todo.samples.map(TodoRowViewState.init)))
    }

    @Test func 붙어있을때_저장소의완료표시가바뀌면_다시그리는지() async {
        // given / when
        _ = repository.toggleTodo(id: 3)
        await runCurrent()

        // then
        #expect(view.state?.todos.filter(\.isDone).map(\.id) == [3])
    }

    @Test func 붙어있을때_할일을누르면_리스너에알리는지() {
        // given / when
        view.listener?.handle(.todoTapped(id: 2))

        // then
        #expect(listener.selectedIDs == [2])
    }
}
