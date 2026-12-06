import Testing
import TodoDomain
import TodoTesting

@MainActor
struct GetTodoUseCaseTests {
    @Test func 불러온목록이있을때_id로찾으면_그할일을돌려주는지() {
        // given
        let useCase = GetTodoUseCaseImpl(repository: FakeTodoRepository())

        // when / then
        #expect(useCase.execute(id: 2) == Todo.samples[1])
        #expect(useCase.execute(id: 9) == nil)
    }

    @Test func 불러오기전일때_id로찾으면_nil인지() {
        // given
        let useCase = GetTodoUseCaseImpl(repository: FakeTodoRepository(todos: nil))

        // when / then
        #expect(useCase.execute(id: 1) == nil)
    }
}
