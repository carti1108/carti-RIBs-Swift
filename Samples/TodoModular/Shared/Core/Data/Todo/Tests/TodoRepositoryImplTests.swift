import Testing
import TodoCoreTesting
import TodoData
import TodoDomain
import TodoTesting

@MainActor
struct TodoRepositoryImplTests {
    private let remote = FakeTodoRemoteDataSource()
    private let repository: TodoRepositoryImpl

    init() {
        repository = TodoRepositoryImpl(remote: remote)
    }

    private func startFetch() -> Task<Result<[Todo], TodoError>, Never> {
        Task { [repository] in
            do throws(TodoError) {
                return .success(try await repository.fetchTodos())
            } catch {
                return .failure(error)
            }
        }
    }

    /// 원격 응답이 올 때까지 기다렸다가 불러온 목록을 돌려준다.
    private func fetch(_ todos: [Todo] = Todo.samples) async throws -> [Todo] {
        let task = startFetch()
        await runCurrent()
        remote.respond(todos: todos)
        return try await task.value.get()
    }

    @Test func 만든직후_목록을보면_불러오기전이라nil인지() {
        // when / then
        #expect(repository.todos == nil)
        #expect(repository.doneTodoIDs.isEmpty)
    }

    @Test func 원격이답했을때_불러오면_DTO를엔티티로바꿔저장하는지() async throws {
        // given / when
        let loaded = try await fetch()

        // then
        #expect(loaded == Todo.samples)
        #expect(repository.todos == Todo.samples)
    }

    @Test func 원격이실패했을때_불러오면_그오류를던지고저장하지않는지() async {
        // given
        let task = startFetch()
        await runCurrent()

        // when
        remote.respond(.failure(.unauthorized))

        // then
        #expect(await task.value == .failure(.unauthorized))
        #expect(repository.todos == nil)
    }

    /// 상태 복원은 목록을 불러오기 전에 일어난다. 완료 표시는 기억해 뒀다가 불러온 목록에 입힌다.
    @Test func 불러오기전에완료표시를복원했을때_불러오면_목록에입히는지() async throws {
        // given
        repository.restoreDoneTodos(ids: [2, 3])
        #expect(repository.doneTodoIDs == [2, 3])

        // when
        let loaded = try await fetch()

        // then
        #expect(loaded.filter(\.isDone).map(\.id) == [2, 3])
        #expect(repository.doneTodoIDs == [2, 3])
    }

    @Test func 불러온뒤_완료표시를뒤집고복원하면_완료id가바뀌는지() async throws {
        // given
        _ = try await fetch()

        // when
        let toggled = repository.toggleTodo(id: 2)

        // then
        #expect(toggled == Todo(id: 2, title: "RIB 문서 읽기", isDone: true))
        #expect(repository.doneTodoIDs == [2])

        // when
        repository.restoreDoneTodos(ids: [1, 3])

        // then
        #expect(repository.doneTodoIDs == [1, 3])
    }

    @Test func 없는id일때_완료표시를뒤집으면_nil인지() async throws {
        // given
        _ = try await fetch()

        // when / then
        #expect(repository.toggleTodo(id: 9) == nil)
    }

    @Test func 불러온뒤_제목으로더하면_가장큰id다음부터끝에붙는지() async throws {
        // given
        _ = try await fetch()

        // when
        let added = repository.addTodos(titles: ["빨래", "장보기"])

        // then
        #expect(added == [Todo(id: 4, title: "빨래", isDone: false), Todo(id: 5, title: "장보기", isDone: false)])
        #expect(repository.todos == Todo.samples + added)
    }

    @Test func 구독하고있을때_불러오면_불러온목록을보내는지() async throws {
        // given
        var iterator = repository.todoUpdates().makeAsyncIterator()

        // when
        _ = try await fetch()

        // then
        #expect(await iterator.next() == Todo.samples)
    }
}
