/// 할 일 저장소. 불러온 목록을 들고 있고, 그 수명은 인스턴스를 만든 RIB을 따른다(ADR-0049).
/// 구현은 `TodoData`의 `TodoRepositoryImpl`이다. 화면은 이 프로토콜을 직접 부르지 않고 UseCase를 거친다.
@MainActor
public protocol TodoRepository: AnyObject {
    /// 불러온 목록. 아직 불러오지 않았으면 nil.
    var todos: [Todo]? { get }
    /// 불러온 목록을 지금 것부터 보내고 바뀔 때마다 다시 보낸다(Kotlin `StateFlow`). 불러오기 전에는 보내지 않는다.
    func todoUpdates() -> AsyncStream<[Todo]>
    /// 원격에서 받아 저장하고, 복원해 둔 완료 표시를 입힌 목록을 돌려준다.
    /// 호출한 Task가 취소되면 요청도 취소되고 `.cancelled`를 던진다. 이때 목록은 저장하지 않는다.
    func fetchTodos() async throws(TodoError) -> [Todo]
    /// 완료 표시를 뒤집고 바뀐 할 일을 돌려준다. 없는 id면 nil.
    func toggleTodo(id: Int64) -> Todo?
    /// 제목마다 완료되지 않은 할 일을 끝에 더하고, 더한 항목을 돌려준다. 불러오기 전에 부르면 계약 위반이다.
    /// 서버에 보내지 않는다. 상태 저장은 완료 표시만 하므로 앱을 다시 열면 사라진다.
    func addTodos(titles: [String]) -> [Todo]
    /// 완료한 할 일 id. 불러오기 전이면 복원해 둔 id.
    var doneTodoIDs: [Int64] { get }
    /// 불러온 뒤면 바로 입히고, 불러오기 전이면 기억했다가 `fetchTodos`가 입힌다.
    func restoreDoneTodos(ids: [Int64])
}
