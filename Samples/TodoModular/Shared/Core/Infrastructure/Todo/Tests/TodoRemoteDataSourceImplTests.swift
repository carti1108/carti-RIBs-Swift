import NetworkInfrastructure
import Testing
import TodoCoreTesting
import TodoData
import TodoDomain
import TodoInfrastructure
import TodoShellTesting
import TodoTesting

@MainActor
struct TodoRemoteDataSourceImplTests {
    private let transport = HTTPTransportRecorder()
    private let dataSource: TodoRemoteDataSourceImpl

    init() {
        dataSource = TodoRemoteDataSourceImpl(transport: transport)
    }

    private func fetch() -> Task<Result<[TodoDTO], TodoError>, Never> {
        Task { [dataSource] in
            do throws(TodoError) {
                return .success(try await dataSource.fetchTodos())
            } catch {
                return .failure(error)
            }
        }
    }

    @Test func 서버가목록을주었을때_가져오면_GET요청을보내고DTO로읽는지() async {
        // given
        let task = fetch()
        await runCurrent()
        #expect(transport.requests == [HTTPRequest(method: .get, path: "/todos")])

        // when
        transport.respond(json: #"[{"id": 1, "title": "우유 \"사기\"", "done": true}, {"id": 2, "title": "운동", "done": false}]"#)

        // then
        #expect(await task.value == .success([
            TodoDTO(id: 1, title: "우유 \"사기\"", done: true),
            TodoDTO(id: 2, title: "운동", done: false),
        ]))
    }

    @Test func 모르는필드가있을때_가져오면_그필드를무시하는지() async {
        // given
        let task = fetch()
        await runCurrent()

        // when
        transport.respond(json: #"[{"id": 9, "title": "새 필드", "done": false, "priority": 3}]"#)

        // then
        #expect(await task.value == .success([TodoDTO(id: 9, title: "새 필드", done: false)]))
    }

    @Test(arguments: [
        #"{"id": 1}"#,
        #"[{"id": "1", "title": "문자열 id", "done": false}]"#,
        #"[{"id": 1, "title": "done 없음"}]"#,
        "not json",
        "",
    ])
    func 본문이목록모양이아닐때_가져오면_unavailable인지(json: String) async {
        // given
        let task = fetch()
        await runCurrent()

        // when
        transport.respond(json: json)

        // then
        #expect(await task.value == .failure(.unavailable))
    }

    @Test(arguments: [199, 300, 404, 500])
    func 성공이아닌상태일때_가져오면_unavailable인지(status: Int) async {
        // given
        let task = fetch()
        await runCurrent()

        // when
        transport.respond(status: status, json: "[]")

        // then
        #expect(await task.value == .failure(.unavailable))
    }

    /// 401은 화면이 다시 로그인으로 보낼 수 있게 따로 알린다.
    @Test func 서버가401을주었을때_가져오면_unauthorized인지() async {
        // given
        let task = fetch()
        await runCurrent()

        // when
        transport.respond(status: 401, json: #"{"title":"토큰 만료"}"#)

        // then
        #expect(await task.value == .failure(.unauthorized))
    }

    @Test func 전송이실패했을때_가져오면_unavailable인지() async {
        // given
        let task = fetch()
        await runCurrent()

        // when
        transport.respond(.failure(.unreachable))

        // then
        #expect(await task.value == .failure(.unavailable))
    }

    @Test func 요청중일때_Task를취소하면_cancelled인지() async {
        // given
        let task = fetch()
        await runCurrent()

        // when
        task.cancel()

        // then
        #expect(await task.value == .failure(.cancelled))
    }
}

@MainActor
struct TodoAPIClientTests {
    private let transport = HTTPTransportRecorder()

    /// 클라이언트는 실패 이유를 구분해 던진다. 원격 저장소 구현이 이를 화면용 오류로 줄인다.
    @Test func 상태코드나본문이틀렸을때_가져오면_이유를구분해던지는지() async {
        // given
        let client = TodoAPIClient(transport: transport)
        let badStatus = Task { () -> TodoAPIError? in
            do throws(TodoAPIError) { _ = try await client.fetchTodos(); return nil } catch { return error }
        }
        await runCurrent()

        // when
        transport.respond(status: 503, json: "")

        // then
        #expect(await badStatus.value == .badStatus(503))

        // given
        let malformed = Task { () -> TodoAPIError? in
            do throws(TodoAPIError) { _ = try await client.fetchTodos(); return nil } catch { return error }
        }
        await runCurrent()

        // when
        transport.respond(json: "{")

        // then
        #expect(await malformed.value == .malformedBody)
    }
}

@MainActor
struct SampleTodoServerTests {
    /// 샘플 앱이 쓰는 가짜 전송이 돌려주는 JSON은 실제 클라이언트로 읽힌다.
    @Test func 샘플서버일때_실제원격구현으로가져오면_샘플목록인지() async throws {
        // given
        let dataSource = TodoRemoteDataSourceImpl(transport: SampleTodoServer())

        // when
        let todos = try await dataSource.fetchTodos()

        // then
        #expect(todos.map { $0.toEntity() } == Todo.samples)
    }

    @Test func 실패횟수를정했을때_요청하면_그만큼503뒤에성공하는지() async throws {
        // given
        let server = SampleTodoServer(failuresBeforeSuccess: 2)
        let request = HTTPRequest(method: .get, path: "/todos")

        // when / then
        #expect(try await server.send(request).status == 503)
        #expect(try await server.send(request).status == 503)
        #expect(try await server.send(request).status == 200)
    }

    @Test func 모르는경로일때_요청하면_404인지() async throws {
        // when
        let response = try await SampleTodoServer().send(HTTPRequest(method: .get, path: "/nope"))

        // then
        #expect(response.status == 404)
    }
}
