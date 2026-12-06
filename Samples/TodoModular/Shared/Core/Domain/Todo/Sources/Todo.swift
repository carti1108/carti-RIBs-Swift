/// 할 일 엔티티. 화면에는 내보내지 않는다. Interactor가 화면 상태로 바꾼다(ADR-0048).
public struct Todo: Identifiable, Equatable, Sendable {
    public let id: Int64
    public let title: String
    public let isDone: Bool

    public init(id: Int64, title: String, isDone: Bool) {
        self.id = id
        self.title = title
        self.isDone = isDone
    }

    public func with(isDone: Bool) -> Todo { Todo(id: id, title: title, isDone: isDone) }
}

extension Array where Element == Todo {
    /// 제목마다 완료되지 않은 새 할 일을 만든다. id는 이 목록의 가장 큰 id 다음부터 붙인다.
    public func newTodos(titles: [String]) -> [Todo] {
        let firstID = (map(\.id).max() ?? 0) + 1
        return titles.enumerated().map { Todo(id: firstID + Int64($0.offset), title: $0.element, isDone: false) }
    }

    /// `ids`에 든 할 일만 완료로 표시한 목록.
    public func markingDone(_ ids: [Int64]) -> [Todo] {
        map { $0.with(isDone: ids.contains($0.id)) }
    }
}
