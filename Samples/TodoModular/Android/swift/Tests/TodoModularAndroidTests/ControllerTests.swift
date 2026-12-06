import AuthTesting
import FeatureLoggedInInterface
import FeatureLoggedOutInterface
import FeatureTodoDetailInterface
import FeatureTodoListInterface
import RIBs
import RIBsChannel
import Testing
import TimeTesting
import TodoAndroidSupport
import TodoChannelViews
import TodoModularAndroid

/// 루트 화면의 화면 트리(JSON). 채널 화면은 싣지 않고 데모 이벤트만 싣는다.
@MainActor
private func tree(_ controller: some RibController) throws -> RibState {
    try RibState(decoding: controller.encodedTree)
}

/// 채널 메시지로 Kotlin 스토어가 볼 화면 트리를 흉내 낸다. 코덱은 브리지 층에 있어 쓰지 않고,
/// 상태는 타입 그대로 기록하고 입력은 채널 화면의 `onAction`으로 넣는다.
@MainActor
private final class RecordingChannel: ChannelHost {
    private struct Placement {
        let feature: String
        let parentId: String?
        let slot: String?
    }

    private final class ScreenID {
        var value = ""
    }

    private struct UnusedActionDecoder: Error {}

    private var mounted: [String: Placement] = [:]
    private var screens: [String: AnyObject] = [:]
    private var states: [String: Any] = [:]
    private lazy var channel = Channel(host: self)

    func send(_ message: String) {
        switch try! ChannelMessage.decode(message) {
        case let .mount(screenId, feature, parentId, slot):
            mounted[screenId] = Placement(feature: feature, parentId: parentId, slot: slot)
        case let .unmount(screenId):
            mounted[screenId] = nil
        default:
            break
        }
    }

    var screenMakers: TodoChannelViewFactory {
        TodoChannelViewFactory(
            loggedOut: maker("LoggedOut"),
            loggedIn: maker("LoggedIn"),
            todoList: maker("TodoList"),
            todoDetail: maker("TodoDetail")
        )
    }

    /// 부모 없이 올라간 화면. 앱과 데모는 하나만 올린다.
    var root: String? {
        let roots = mounted.filter { $0.value.parentId == nil }.map(\.key)
        precondition(roots.count <= 1, "expected one root screen, got \(roots)")
        return roots.first
    }

    func feature(_ screenId: String?) -> String? {
        screenId.flatMap { mounted[$0]?.feature }
    }

    func child(of parentId: String?, in slot: LoggedInSlot) -> String? {
        mounted.first { $0.value.parentId == parentId && $0.value.slot == slot.rawValue }?.key
    }

    func state<State>(_ screenId: String?, as type: State.Type) -> State? {
        screenId.flatMap { states[$0] as? State }
    }

    /// 올라가 있는 화면에만 입력을 넣는다. Kotlin도 내려간 화면에는 보낼 수 없다.
    func send<State, Action>(_ action: Action, to screenId: String?, of type: ChannelScreen<State, Action>.Type) {
        guard let screenId, mounted[screenId] != nil,
              let screen = screens[screenId] as? ChannelScreen<State, Action>
        else {
            Issue.record("screen \(String(describing: screenId)) is not mounted as \(type)")
            return
        }
        screen.onAction?(action)
    }

    private func maker<State, Action>(_ feature: String) -> @MainActor () -> ChannelScreen<State, Action> {
        { [unowned self] in
            let id = ScreenID()
            let screen: ChannelScreen<State, Action> = channel.makeScreen(
                feature: feature,
                encodeState: { [unowned self] state in
                    states[id.value] = state
                    return .null
                },
                decodeAction: { _ in throw UnusedActionDecoder() }
            )
            id.value = screen.id
            screens[screen.id] = screen
            return screen
        }
    }
}

private typealias LoggedOutChannel = ChannelScreen<LoggedOutViewState, LoggedOutViewAction>
private typealias TodoListChannel = ChannelScreen<TodoListViewState, TodoListViewAction>

@MainActor
struct TodoAppControllerTests {
    private let auth = FakeAuthRemoteDataSource()
    private let recorder = RecordingChannel()
    private let controller: TodoAppController

    init() {
        controller = TodoAppController(authRemoteDataSource: auth, clock: ManualClock(), features: recorder.screenMakers, sink: { _ in })
    }

    private func logIn() async {
        recorder.send(.loginTapped(rawName: "carti"), to: recorder.root, of: LoggedOutChannel.self)
        await runCurrent()
        auth.respond(.success(userName: "carti"))
        await runCurrent()
    }

    @Test func 처음시작하면_로그아웃화면을맨위에올리는지() {
        // given / when
        let restored = controller.start(savedState: nil)

        // then
        #expect(restored == false)
        #expect(recorder.feature(recorder.root) == "LoggedOut")
        controller.stop()
    }

    @Test func 로그아웃화면일때_로그인에성공하면_로그인화면의list슬롯에목록을올리는지() async {
        // given
        controller.start(savedState: nil)
        let loggedOut = recorder.root

        // when
        recorder.send(.loginTapped(rawName: " carti "), to: loggedOut, of: LoggedOutChannel.self)
        await runCurrent()
        let isLoading = recorder.state(loggedOut, as: LoggedOutViewState.self)?.isLoading
        auth.respond(.success(userName: "carti"))
        await runCurrent()

        // then
        #expect(isLoading == true)
        let loggedIn = recorder.root
        #expect(recorder.feature(loggedIn) == "LoggedIn")
        #expect(recorder.state(loggedIn, as: LoggedInViewState.self)?.userName == "carti")
        #expect(recorder.feature(recorder.child(of: loggedIn, in: .list)) == "TodoList")
        #expect(recorder.child(of: loggedIn, in: .detail) == nil)
        controller.stop()
    }

    /// 상세가 닫히면 detail 슬롯이 비고 목록은 그대로 남는다(ADR-0030).
    @Test func 상세가열려있을때_뒤로가기하면_상세를내리고다른상세를열수있는지() async throws {
        // given
        controller.start(savedState: nil)
        await logIn()
        let loggedIn = recorder.root
        let list = recorder.child(of: loggedIn, in: .list)
        recorder.send(.todoTapped(id: 2), to: list, of: TodoListChannel.self)
        #expect(recorder.feature(recorder.child(of: loggedIn, in: .detail)) == "TodoDetail")

        // when
        let handled = controller.handleBackPress()

        // then
        #expect(handled)
        #expect(recorder.child(of: loggedIn, in: .detail) == nil)
        #expect(recorder.child(of: loggedIn, in: .list) == list)
        recorder.send(.todoTapped(id: 1), to: list, of: TodoListChannel.self)
        let detail = recorder.child(of: loggedIn, in: .detail)
        #expect(recorder.state(detail, as: TodoDetailViewState.self)?.title == "우유 사기")
        controller.stop()
    }

    @Test func 상세를연상태를저장했을때_되살리면_detail슬롯에같은상세를올리는지() async throws {
        // given
        controller.start(savedState: nil)
        await logIn()
        recorder.send(.todoTapped(id: 2), to: recorder.child(of: recorder.root, in: .list), of: TodoListChannel.self)
        let saved = try #require(controller.saveState())
        controller.stop()
        let restoredRecorder = RecordingChannel()
        let restored = TodoAppController(authRemoteDataSource: FakeAuthRemoteDataSource(), clock: ManualClock(), features: restoredRecorder.screenMakers, sink: { _ in })

        // when
        let didRestore = restored.start(savedState: saved)
        // 상세는 목록을 불러온 뒤에 열린다(ADR-0032).
        await runCurrent()

        // then
        #expect(didRestore)
        let detail = restoredRecorder.child(of: restoredRecorder.root, in: .detail)
        #expect(restoredRecorder.feature(detail) == "TodoDetail")
        #expect(restoredRecorder.state(detail, as: TodoDetailViewState.self)?.title == "RIB 문서 읽기")
        restored.stop()
    }
}

@MainActor
struct FeatureDemoControllerTests {
    private let recorder = RecordingChannel()

    private func makeDemo(_ feature: DemoFeature) -> FeatureDemoController {
        FeatureDemoController(feature: feature, authRemoteDataSource: FakeAuthRemoteDataSource(), clock: ManualClock(), features: recorder.screenMakers, sink: { _ in })
    }

    @Test(arguments: [
        (DemoFeature.loggedOut, "LoggedOut"),
        (.loggedIn, "LoggedIn"),
        (.todoList, "TodoList"),
        (.todoDetail, "TodoDetail"),
    ])
    func 피처를고르면_그피처만맨위에올리는지(feature: DemoFeature, expectedFeature: String) throws {
        // given
        let demo = makeDemo(feature)

        // when
        let restored = demo.start(savedState: nil)

        // then
        #expect(restored == false)
        #expect(try tree(demo)["kind"]?.stringValue == HostScreenKind.root)
        #expect(recorder.feature(recorder.root) == expectedFeature)
        #expect(demo.saveState() == nil)
        demo.stop()
        #expect(recorder.root == nil)
    }

    @Test func 로그인데모일때_목록항목을누르면_실제상세를열고뒤로가기로닫는지() {
        // given
        let demo = makeDemo(.loggedIn)
        demo.start(savedState: nil)
        let loggedIn = recorder.root
        let list = recorder.child(of: loggedIn, in: .list)
        #expect(recorder.feature(list) == "TodoList")

        // when
        recorder.send(.todoTapped(id: 1), to: list, of: TodoListChannel.self)
        let detail = recorder.child(of: loggedIn, in: .detail)
        let handled = demo.handleBackPress()

        // then
        #expect(recorder.state(detail, as: TodoDetailViewState.self)?.title == "우유 사기")
        #expect(handled)
        #expect(recorder.child(of: loggedIn, in: .detail) == nil)
        #expect(recorder.child(of: loggedIn, in: .list) == list)
        demo.stop()
    }

    @Test func 목록데모일때_항목을누르면_부모이벤트를보이고항목을토글하는지() async throws {
        // given
        let demo = makeDemo(.todoList)
        demo.start(savedState: nil)
        await runCurrent()
        let list = recorder.root

        // when
        recorder.send(.todoTapped(id: 1), to: list, of: TodoListChannel.self)
        await runCurrent()

        // then
        #expect(try tree(demo)["event"]?.stringValue == "didSelectTodo(id: 1)")
        #expect(recorder.state(list, as: TodoListViewState.self)?.todos.first?.isDone == true)
        demo.stop()
    }
}
