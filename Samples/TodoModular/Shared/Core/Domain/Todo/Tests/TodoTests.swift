import Testing
import TodoDomain

struct TodoTests {
    @Test func 빈목록일때_새할일을만들면_id가1부터인지() {
        // when / then
        #expect([Todo]().newTodos(titles: ["첫 할 일", "둘째"]).map(\.id) == [1, 2])
    }

    @Test func id가흩어진목록일때_새할일을만들면_가장큰id다음부터인지() {
        // given
        let todos = [Todo(id: 7, title: "가", isDone: true), Todo(id: 3, title: "나", isDone: false)]

        // when
        let added = todos.newTodos(titles: ["다"])

        // then
        #expect(added == [Todo(id: 8, title: "다", isDone: false)])
    }

    @Test func 완료id를주면_그id만완료로표시하는지() {
        // given
        let todos = [Todo(id: 1, title: "가", isDone: true), Todo(id: 2, title: "나", isDone: false)]

        // when / then
        #expect(todos.markingDone([2]).map(\.isDone) == [false, true])
    }
}
