import FeatureLoggedInAndroid
import FeatureLoggedOutAndroid
import RIBsChannel
import FeatureTodoDetailAndroid
import FeatureTodoListAndroid
import RIBs
import Testing
import TodoAndroidSupport
import TodoCore
import TodoCoreTesting
import TodoModularAndroid

/// 화면 트리(JSON)에서 노드를 읽는 도우미.
@MainActor
private func tree(_ controller: some RibController) throws -> RibState {
    try RibState(decoding: controller.encodedTree)
}

/// 코덱은 브리지 층에 있어 여기서는 쓰지 않는다. 테스트는 화면의 `send`로 입력을 넣는다.
@MainActor
private final class DiscardingChannelHost: ChannelHost {
    func send(_ message: String) {}
}

private struct UnusedActionDecoder: Error {}

@MainActor
private func makeTestChannelScreens() -> AndroidChannelScreens {
    let channel = Channel(host: DiscardingChannelHost())
    func maker<State, Action>(_ feature: String) -> @MainActor () -> ChannelScreen<State, Action> {
        {
            channel.makeScreen(
                feature: feature,
                encodeState: { _ in .null },
                decodeAction: { _ in throw UnusedActionDecoder() }
            )
        }
    }
    return AndroidChannelScreens(
        loggedOut: maker("LoggedOut"),
        loggedIn: maker("LoggedIn"),
        todoList: maker("TodoList"),
        todoDetail: maker("TodoDetail")
    )
}

private func child(_ state: RibState?) -> RibState? { state?["child"]?.stateValue }
private func kind(_ state: RibState?) -> String? { state?["kind"]?.stringValue }
private func id(_ state: RibState?) throws -> Int64 { try #require(state?["id"]?.intValue) }

@MainActor
struct TodoAppControllerTests {
    private let auth = FakeAuthService()
    private let controller: TodoAppController

    init() {
        controller = TodoAppController(authService: auth, clock: ManualClock(), channelScreens: makeTestChannelScreens(), sink: { _ in })
    }

    @Test func startsAtLoggedOutScreen() throws {
        #expect(controller.start(savedState: nil) == false)

        #expect(kind(child(try tree(controller))) == LoggedOutAndroidViewFactory.kind)
        controller.stop()
    }

    @Test func loginShowsLoggedInWithTodoList() async throws {
        controller.start(savedState: nil)
        let loggedOut = try #require(controller.screen(id: try id(child(try tree(controller))), as: LoggedOutAndroidScreen.self))

        loggedOut.send(.loginTapped(rawName: " carti "))
        await runCurrent()
        #expect(loggedOut.currentState.isLoading)
        auth.respond(.success(userName: "carti"))
        await runCurrent()

        let loggedInNode = child(try tree(controller))
        #expect(kind(loggedInNode) == LoggedInAndroidViewFactory.kind)
        let loggedIn = try #require(controller.screen(id: try id(loggedInNode), as: LoggedInAndroidScreen.self))
        #expect(loggedIn.currentState.userName == "carti")
        #expect(kind(child(loggedInNode)) == TodoListAndroidViewFactory.kind)
        controller.stop()
    }

    /// 화면 트리의 `child`는 맨 위 화면이다. 상세가 닫히면 다시 붙이지 않아도 목록이 나온다(ADR-0030).
    @Test func backPressClosesDetailAndAnotherCanOpen() async throws {
        controller.start(savedState: nil)
        let loggedOut = try #require(controller.screen(id: try id(child(try tree(controller))), as: LoggedOutAndroidScreen.self))
        loggedOut.send(.loginTapped(rawName: "carti"))
        await runCurrent()
        auth.respond(.success(userName: "carti"))
        await runCurrent()
        let listNode = child(child(try tree(controller)))
        try #require(controller.screen(id: try id(listNode), as: TodoListAndroidScreen.self)).send(.todoTapped(id: 2))
        #expect(kind(child(child(try tree(controller)))) == TodoDetailAndroidViewFactory.kind)

        #expect(controller.handleBackPress())

        let top = child(child(try tree(controller)))
        #expect(kind(top) == TodoListAndroidViewFactory.kind)
        #expect(try id(top) == id(listNode))

        // 트리에 상세가 남아 있으면 다음 상세가 열리지 않는다.
        try #require(controller.screen(id: try id(top), as: TodoListAndroidScreen.self)).send(.todoTapped(id: 1))
        let detailNode = child(child(try tree(controller)))
        let detail = try #require(controller.screen(id: try id(detailNode), as: TodoDetailAndroidScreen.self))
        #expect(detail.currentState.title == "우유 사기")
        controller.stop()
    }

    @Test func restoresOpenDetailFromSavedState() async throws {
        controller.start(savedState: nil)
        let loggedOut = try #require(controller.screen(id: try id(child(try tree(controller))), as: LoggedOutAndroidScreen.self))
        loggedOut.send(.loginTapped(rawName: "carti"))
        await runCurrent()
        auth.respond(.success(userName: "carti"))
        await runCurrent()
        let listNode = child(child(try tree(controller)))
        try #require(controller.screen(id: try id(listNode), as: TodoListAndroidScreen.self)).send(.todoTapped(id: 2))
        let saved = try #require(controller.saveState())
        controller.stop()

        let restored = TodoAppController(authService: FakeAuthService(), clock: ManualClock(), channelScreens: makeTestChannelScreens(), sink: { _ in })
        #expect(restored.start(savedState: saved))
        // 상세는 목록을 불러온 뒤에 열린다(ADR-0032).
        await runCurrent()
        let detailNode = child(child(try tree(restored)))
        #expect(kind(detailNode) == TodoDetailAndroidViewFactory.kind)
        let detail = try #require(restored.screen(id: try id(detailNode), as: TodoDetailAndroidScreen.self))
        #expect(detail.currentState.title == "RIB 문서 읽기")
        restored.stop()
    }
}

@MainActor
struct FeatureDemoControllerTests {
    private func makeDemo(_ feature: DemoFeature) -> FeatureDemoController {
        FeatureDemoController(feature: feature, authService: FakeAuthService(), clock: ManualClock(), channelScreens: makeTestChannelScreens(), sink: { _ in })
    }

    @Test(arguments: [
        (DemoFeature.loggedOut, LoggedOutAndroidViewFactory.kind),
        (.loggedIn, LoggedInAndroidViewFactory.kind),
        (.todoList, TodoListAndroidViewFactory.kind),
        (.todoDetail, TodoDetailAndroidViewFactory.kind),
    ])
    func showsOnlyTheChosenFeature(feature: DemoFeature, expectedKind: String) throws {
        let demo = makeDemo(feature)

        #expect(demo.start(savedState: nil) == false)

        let root = try tree(demo)
        #expect(kind(root) == HostScreenKind.root)
        #expect(kind(child(root)) == expectedKind)
        #expect(demo.saveState() == nil)
        demo.stop()
    }

    @Test func loggedInDemoUsesPlaceholderChildrenAndRoutesToDetail() throws {
        let demo = makeDemo(.loggedIn)
        demo.start(savedState: nil)
        let listNode = child(child(try tree(demo)))
        #expect(kind(listNode) == HostScreenKind.placeholder)

        try #require(demo.screen(id: try id(listNode), as: PlaceholderScreen.self)).tapAction()

        let detailNode = child(child(try tree(demo)))
        let detail = try #require(demo.screen(id: try id(detailNode), as: PlaceholderScreen.self))
        #expect(detail.currentState.title == "자리표시 상세 #1")
        #expect(demo.handleBackPress())
        #expect(kind(child(child(try tree(demo)))) == HostScreenKind.placeholder)
        demo.stop()
    }

    @Test func todoListDemoShowsParentEventAndTogglesSelectedTodo() async throws {
        let demo = makeDemo(.todoList)
        demo.start(savedState: nil)
        await runCurrent()
        let listNode = child(try tree(demo))
        let list = try #require(demo.screen(id: try id(listNode), as: TodoListAndroidScreen.self))

        list.send(.todoTapped(id: 1))
        await runCurrent()

        #expect(try tree(demo)["event"]?.stringValue == "didSelectTodo(id: 1)")
        #expect(list.currentState.todos.first?.isDone == true)
        demo.stop()
    }
}
