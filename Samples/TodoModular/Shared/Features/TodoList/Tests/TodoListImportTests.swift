import FeatureTodoListInterface
import FeatureTodoListTesting
import PresentationCommonTesting
import RIBs
import Testing
import TimeTesting
import TodoDomain
import TodoTesting

@testable import FeatureTodoList

/// 뷰가 받은 텍스트 파일(끌어다 놓기·파일 선택)을 `fileReceived` 하나로 넘기면 줄마다 할 일로 추가한다(#31).
@MainActor
final class TodoListImportTests {
    private let repository = FakeTodoRepository()
    private let views = FakeTodoListViewFactory()
    private let parent = TestParentRouter()
    private let router: any ViewableRouting

    init() async {
        let dependency = FakeTodoListDependency(repository: repository)
        router = TodoListBuilder(dependency: dependency, viewFactory: views).build(listener: FakeTodoListListener())
        parent.attach(router)
        await runCurrent()
    }

    isolated deinit {
        parent.detach(router)
    }

    private var view: FakeTodoListView { views.views.last! }

    @Test func 공백과빈줄이섞인파일일때_받으면_다듬은줄만더하는지() async {
        // given / when
        view.listener?.handle(.fileReceived(name: "할일.txt", text: "  빨래 \r\n\n장보기\n   \n"))
        await runCurrent()

        // then
        let todos = repository.todos ?? []
        #expect(todos.suffix(2).map(\.title) == ["빨래", "장보기"])
        #expect(view.state?.todos == todos.map(TodoRowViewState.init))
        #expect(view.state?.notice == "할일.txt에서 2개를 추가했습니다")
    }

    @Test func 줄이없는파일일때_받으면_더하지않고알리는지() async {
        // given / when
        view.listener?.handle(.fileReceived(name: "빈.txt", text: " \n\t\n"))
        await runCurrent()

        // then
        #expect(repository.todos == Todo.samples)
        #expect(view.state?.notice == "빈.txt에 추가할 줄이 없습니다")
    }

    @Test func 상한을넘는파일일때_받으면_상한까지만더하고나머지를알리는지() async {
        // given
        let limit = TodoListInteractor.maxImportedTodos
        let lines = (1...(limit + 3)).map { "할 일 \($0)" }

        // when
        view.listener?.handle(.fileReceived(name: "많음.txt", text: lines.joined(separator: "\n")))
        await runCurrent()

        // then
        #expect(repository.todos?.count == Todo.samples.count + limit)
        #expect(view.state?.notice == "많음.txt에서 \(limit)개를 추가했습니다. 나머지 3줄은 넘겼습니다")
    }
}

/// 목록을 불러오기 전에는 추가하지 않는다. 불러온 목록이 추가한 항목을 덮어쓰기 때문이다.
@MainActor
final class TodoListImportBeforeLoadTests {
    private let repository = FakeTodoRepository(todos: nil)
    private let views = FakeTodoListViewFactory()
    private let parent = TestParentRouter()
    private let router: any ViewableRouting

    init() async {
        let dependency = FakeTodoListDependency(repository: repository)
        router = TodoListBuilder(dependency: dependency, viewFactory: views).build(listener: FakeTodoListListener())
        parent.attach(router)
        await runCurrent()
    }

    isolated deinit {
        parent.detach(router)
    }

    @Test func 불러오기전일때_파일을받으면_더하지않고알리는지() async {
        // given
        let view = views.views.last!

        // when
        view.listener?.handle(.fileReceived(name: "할일.txt", text: "빨래"))
        await runCurrent()

        // then
        #expect(repository.todos == nil)
        #expect(view.state?.notice == "목록을 불러온 뒤에 추가할 수 있습니다")
    }
}
