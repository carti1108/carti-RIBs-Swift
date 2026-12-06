import TodoData
import TodoDomain

extension Todo {
    /// 테스트와 Example이 쓰는 할 일 세 개. `SampleTodoServer`가 돌려주는 목록과 같다.
    public static let samples = [
        Todo(id: 1, title: "우유 사기", isDone: false),
        Todo(id: 2, title: "RIB 문서 읽기", isDone: false),
        Todo(id: 3, title: "운동하기", isDone: false),
    ]
}

extension TodoDTO {
    public init(_ todo: Todo) {
        self.init(id: todo.id, title: todo.title, done: todo.isDone)
    }
}
