import AuthTesting
import FeatureLoggedInInterface
import FeatureLoggedInTesting
import FeatureLoggedOutInterface
import FeatureLoggedOutTesting
import FeatureTodoDetailInterface
import FeatureTodoDetailTesting
import FeatureTodoListInterface
import FeatureTodoListTesting
import RIBs
import Testing
import TodoAppRoot
import NetworkInfrastructure
import TimeTesting
import TodoCoreTesting
import TodoDomain
import TodoInfrastructure
import TodoShellTesting
import TodoTesting

@MainActor
final class FakeRootView: RootViewControllable {
    var screen: (any ViewControllable)?
    func showScreen(_ screen: any ViewControllable) { self.screen = screen }
    func hideScreen(_ screen: any ViewControllable) { if self.screen === screen { self.screen = nil } }
}

/// 피처별 가짜 팩토리를 묶어 앱 전체 팩토리로 쓴다.
@MainActor
final class FakeAppViewFactory: TodoAppViewFactory {
    let root = FakeRootView()
    let loggedOut = FakeLoggedOutViewFactory()
    let loggedIn = FakeLoggedInViewFactory()
    let todoList = FakeTodoListViewFactory()
    let todoDetail = FakeTodoDetailViewFactory()

    func makeRootView() -> FakeRootView { root }
    func makeLoggedOutView() -> any LoggedOutViewContract { loggedOut.makeLoggedOutView() }
    func makeLoggedInView() -> any LoggedInViewContract { loggedIn.makeLoggedInView() }
    func makeTodoListView() -> any TodoListViewContract { todoList.makeTodoListView() }
    func makeTodoDetailView() -> any TodoDetailViewContract { todoDetail.makeTodoDetailView() }
}

@MainActor
final class FakeHost: ViewHost {
    var shown: FakeRootView?
    var hidden = false
    func show(_ view: FakeRootView) { shown = view }
    func hide(_ view: FakeRootView) { hidden = true }
}

/// 실제 피처 Impl을 모두 이은 통합 테스트. `LoginShared`의 `LoginAppTests`와 같은 흐름이다.
@MainActor
final class TodoAppTests {
    private let factory = FakeAppViewFactory()
    private let host = FakeHost()
    private let auth = FakeAuthRemoteDataSource()
    private let clock = ManualClock()
    private let app: TodoApp<FakeAppViewFactory>

    init() {
        app = TodoApp(viewFactory: factory, authRemoteDataSource: auth, clock: clock)
    }

    isolated deinit {
        app.stop()
    }

    private var loggedOut: FakeLoggedOutView { factory.loggedOut.views.last! }

    private func startLoggedIn() async throws {
        try app.start(host: host)
        loggedOut.listener?.handle(.loginTapped(rawName: "carti"))
        await runCurrent()
        auth.respond(.success(userName: "carti"))
        await runCurrent()
    }

    /// 셸 기능 기록기로 나간 요청을 확인하고 응답을 넣는다(ADR-0044). 화면 테스트는 Data·Infrastructure를 모르므로 앱 루트에서 보인다.
    @Test func 로그인해목록요청이나갔을때_응답을넣으면_받은할일을보여주는지() async throws {
        // given
        let transport = HTTPTransportRecorder()
        let remoteFactory = FakeAppViewFactory()
        let remoteAuth = FakeAuthRemoteDataSource()
        let remote = TodoApp(
            viewFactory: remoteFactory,
            authRemoteDataSource: remoteAuth,
            todoRemoteDataSource: TodoRemoteDataSourceImpl(transport: transport),
            clock: ManualClock()
        )
        defer { remote.stop() }
        try remote.start(host: FakeHost())
        remoteFactory.loggedOut.views.last?.listener?.handle(.loginTapped(rawName: "carti"))
        await runCurrent()
        remoteAuth.respond(.success(userName: "carti"))
        await runCurrent()
        try #require(transport.calls.count == 1)
        guard case .send(let request, let reply) = transport.calls[0] else { return }
        #expect(request == HTTPRequest(method: .get, path: "/todos"))

        // when
        reply.succeed(HTTPResponse(status: 200, body: Array(#"[{"id": 5, "title": "장보기", "done": true}]"#.utf8)))
        await runCurrent()

        // then
        #expect(remoteFactory.todoList.views.last?.state?.todos == [TodoRowViewState(id: 5, title: "장보기", isDone: true)])
        #expect(transport.pendingCalls.isEmpty)
    }

    @Test func startShowsLoggedOut() throws {
        try app.start(host: host)

        #expect(host.shown === factory.root)
        #expect(factory.root.screen === loggedOut)
    }

    @Test func 시작했을때_로그인하면_샘플서버의목록을보여주는지() async throws {
        // given / when
        try await startLoggedIn()

        // then
        let loggedIn = try #require(factory.loggedIn.views.last)
        #expect(factory.root.screen === loggedIn)
        #expect(loggedIn.state?.userName == "carti")
        #expect(loggedIn.screen === factory.todoList.views.last)
        #expect(factory.todoList.views.last?.state?.todos == Todo.samples.map { TodoRowViewState(id: $0.id, title: $0.title, isDone: $0.isDone) })
    }

    @Test func detailToggleReachesListAndBackPopsDetail() async throws {
        try await startLoggedIn()
        factory.todoList.views.last?.listener?.handle(.todoTapped(id: 1))

        factory.todoDetail.views.last?.listener?.handle(.toggleDoneTapped)
        await runCurrent()
        #expect(factory.todoList.views.last?.state?.todos.filter(\.isDone).map(\.id) == [1])

        #expect(app.handleBackPress())
        #expect(factory.loggedIn.views.last?.screen === factory.todoList.views.last)
        #expect(!app.handleBackPress())
    }

    @Test func logoutReturnsToFreshLoggedOut() async throws {
        try await startLoggedIn()

        factory.loggedIn.views.last?.listener?.handle(.logoutTapped)

        #expect(factory.loggedOut.views.count == 2)
        #expect(factory.root.screen === loggedOut)
    }

    @Test func backOnLoggedOutIsNotHandled() throws {
        try app.start(host: host)

        #expect(!app.handleBackPress())
    }

    @Test func savedStateRestoresUserOpenDetailAndDoneTodos() async throws {
        try await startLoggedIn()
        factory.todoList.views.last?.listener?.handle(.todoTapped(id: 3))
        factory.todoDetail.views.last?.listener?.handle(.toggleDoneTapped)
        let saved = app.saveState()
        app.stop()

        let restoredFactory = FakeAppViewFactory()
        let restored = TodoApp(viewFactory: restoredFactory, authRemoteDataSource: FakeAuthRemoteDataSource(), clock: ManualClock())
        try restored.start(host: FakeHost(), savedState: saved)
        await runCurrent()

        #expect(restoredFactory.loggedOut.views.isEmpty)
        #expect(restoredFactory.loggedIn.views.last?.state?.userName == "carti")
        #expect(restoredFactory.loggedIn.views.last?.screen === restoredFactory.todoDetail.views.last)
        #expect(restoredFactory.todoDetail.views.last?.state?.title == "운동하기")
        #expect(restoredFactory.todoDetail.views.last?.state?.isDone == true)
        restored.stop()
    }

    /// 목록을 불러오는 중에 다시 저장해도 복원하려던 상세와 완료 표시를 잃지 않는다(ADR-0016, ADR-0048).
    @Test func 목록을불러오는중일때_다시저장하면_열려던상세와완료표시를잃지않는지() async throws {
        // given
        try await startLoggedIn()
        factory.todoList.views.last?.listener?.handle(.todoTapped(id: 3))
        factory.todoDetail.views.last?.listener?.handle(.toggleDoneTapped)
        let saved = app.saveState()
        app.stop()

        let remote = FakeTodoRemoteDataSource()
        let restoredFactory = FakeAppViewFactory()
        let restored = TodoApp(
            viewFactory: restoredFactory, authRemoteDataSource: FakeAuthRemoteDataSource(), todoRemoteDataSource: remote, clock: ManualClock()
        )

        // when
        try restored.start(host: FakeHost(), savedState: saved)
        await runCurrent()

        // then
        #expect(restoredFactory.todoList.views.last?.state?.isLoading == true)
        #expect(restoredFactory.todoDetail.views.isEmpty)
        // 상세 Router는 아직 없지만 열려던 id와 완료 표시는 그대로 저장된다.
        #expect(restored.saveState().contains(#""doneIds":[3],"openDetailId":3"#))

        // when
        remote.respond(todos: Todo.samples)
        await runCurrent()

        // then
        #expect(restoredFactory.loggedIn.views.last?.screen === restoredFactory.todoDetail.views.last)
        #expect(restoredFactory.todoDetail.views.last?.state?.title == "운동하기")
        #expect(restoredFactory.todoDetail.views.last?.state?.isDone == true)
        restored.stop()
    }

    @Test func corruptSavedStateIsRejectedWithoutStarting() {
        #expect(throws: RibStateDecodingError.self) {
            try app.start(host: host, savedState: "{not json")
        }
        #expect(host.shown == nil)
    }
}
