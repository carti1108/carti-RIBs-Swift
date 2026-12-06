import TodoDomain

/// 할 일 원격 저장소. 저장소 구현이 필요로 하는 것만 둔다. 구현은 `TodoInfrastructure`의 `TodoRemoteDataSourceImpl`이다.
@MainActor
public protocol TodoRemoteDataSource: AnyObject {
    /// 실패 이유는 화면이 다르게 다루는 세 가지로 줄여 던진다. 호출한 Task가 취소되면 `.cancelled`.
    func fetchTodos() async throws(TodoError) -> [TodoDTO]
}
