import FeatureTodoListInterface
import FeatureTodoListTesting
import PresentationCommonTesting
import RIBs
import Testing
import TimeTesting
import TodoDomain
import TodoTesting

@testable import FeatureTodoList

/// 저장소가 아직 비어 있을 때 목록이 원격에서 불러오는 흐름(ADR-0048).
@MainActor
final class TodoListLoadingTests {
    private let repository = FakeTodoRepository(todos: nil)
    private let views = FakeTodoListViewFactory()
    private let parent = TestParentRouter()
    private let listener = FakeTodoListListener()
    private let router: any ViewableRouting
    private let sampleRows = Todo.samples.map(TodoRowViewState.init)

    init() async {
        let dependency = FakeTodoListDependency(repository: repository)
        router = TodoListBuilder(dependency: dependency, viewFactory: views).build(listener: listener)
        parent.attach(router)
        await runCurrent()
    }

    isolated deinit {
        parent.detach(router)
    }

    private var view: FakeTodoListView { views.views.last! }

    @Test func 불러오는중일때_응답이오면_로딩을끄고목록을그리는지() async {
        // given
        #expect(view.state == TodoListViewState(todos: [], isLoading: true))
        #expect(repository.fetchRequests == 1)

        // when
        repository.respond(.success(Todo.samples))
        await runCurrent()

        // then
        #expect(view.state == TodoListViewState(todos: sampleRows))
        #expect(repository.todos == Todo.samples)
    }

    /// 불러오기 전에 복원된 완료 표시는 첫 렌더부터 입혀져 있다. 표시 없는 목록을 먼저 그렸다 고치지 않는다.
    @Test func 완료표시가복원돼있을때_응답이오면_표시를입힌목록을한번만그리는지() async {
        // given
        repository.restoreDoneTodos(ids: [2])
        let rendersBefore = view.states.count

        // when
        repository.respond(.success(Todo.samples))
        await runCurrent()

        // then
        #expect(view.states.count == rendersBefore + 1)
        #expect(view.state?.todos.filter(\.isDone).map(\.id) == [2])
        #expect(view.state?.isLoading == false)
    }

    @Test func 뗀뒤일때_응답이오면_저장하지도그리지도않는지() async {
        // given
        parent.detach(router)

        // when
        repository.respond(.success(Todo.samples))
        await runCurrent()

        // then
        #expect(repository.todos == nil)
        #expect(view.state?.todos == [])
        parent.attach(router)  // deinit의 detach와 짝을 맞춘다.
    }

    /// 인증이 거절되면 다시 시도 문구 대신 부모에게 다시 로그인이 필요하다고 알린다.
    @Test func 불러오는중일때_인증이거절되면_부모에게다시로그인을요청하는지() async {
        // given / when
        repository.respond(.failure(.unauthorized))
        await runCurrent()

        // then
        #expect(listener.signInRequests == 1)
        #expect(view.state == TodoListViewState(todos: []))
    }

    @Test func 불러오기가실패했을때_다시시도하면_다시불러오는지() async {
        // given
        repository.respond(.failure(.unavailable))
        await runCurrent()
        #expect(view.state == TodoListViewState(todos: [], errorMessage: TodoListInteractor.loadError))

        // when
        view.listener?.handle(.retryTapped)
        await runCurrent()

        // then
        #expect(view.state == TodoListViewState(todos: [], isLoading: true))
        #expect(repository.fetchRequests == 2)

        // when
        repository.respond(.success(Todo.samples))
        await runCurrent()

        // then
        #expect(view.state == TodoListViewState(todos: sampleRows))
    }

    @Test func 불러오는중일때_다시시도하면_요청을더보내지않는지() async {
        // given / when
        view.listener?.handle(.retryTapped)
        await runCurrent()

        // then
        #expect(repository.fetchRequests == 1)
    }

    /// 떼면 요청이 취소되고 오류로 그리지 않는다. 다시 붙으면 처음부터 불러온다.
    @Test func 불러오는중일때_뗐다가다시붙이면_취소하고처음부터불러오는지() async {
        // given / when
        parent.detach(router)
        await runCurrent()

        // then
        #expect(repository.fetchCancellations == 1)
        #expect(view.state == TodoListViewState(todos: []))

        // when
        parent.attach(router)
        await runCurrent()

        // then
        #expect(repository.fetchRequests == 2)
        #expect(view.state == TodoListViewState(todos: [], isLoading: true))
    }
}

@MainActor
struct TodoListLoadedRepositoryTests {
    /// 이미 채워진 저장소면 다시 불러오지 않는다(상세에서 돌아왔을 때 등).
    @Test func 불러온저장소일때_붙이면_다시불러오지않는지() async {
        // given
        let repository = FakeTodoRepository()
        let views = FakeTodoListViewFactory()
        let parent = TestParentRouter()
        let dependency = FakeTodoListDependency(repository: repository)
        let router = TodoListBuilder(dependency: dependency, viewFactory: views).build(listener: FakeTodoListListener())

        // when
        parent.attach(router)
        await runCurrent()

        // then
        #expect(repository.fetchRequests == 0)
        #expect(views.views.last?.state == TodoListViewState(todos: Todo.samples.map(TodoRowViewState.init)))
        parent.detach(router)
    }
}
