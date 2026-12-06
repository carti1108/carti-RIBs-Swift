import TodoDomain

/// 서버가 주는 할 일의 모양. 필드 이름이 엔티티(`Todo.isDone`)와 달라 따로 둔다. 모르는 필드는 무시한다.
/// JSON 해석은 Infrastructure가 한다. 이 모듈은 Foundation을 쓰지 않는다(ADR-0049).
public struct TodoDTO: Codable, Equatable, Sendable {
    public let id: Int64
    public let title: String
    public let done: Bool

    public init(id: Int64, title: String, done: Bool) {
        self.id = id
        self.title = title
        self.done = done
    }

    public func toEntity() -> Todo { Todo(id: id, title: title, isDone: done) }
}
