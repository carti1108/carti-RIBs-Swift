import NetworkInfrastructure
import TodoData
import TodoDomain

/// 할 일 API로 구현한 원격 저장소. 실패 이유는 화면이 다르게 다루는 세 가지(취소, 지금 못 가져옴, 인증 거절)로 줄인다.
/// 상태 코드와 Problem Details는 `TodoAPIClient`의 `TodoAPIError`에 남는다.
@MainActor
public final class TodoRemoteDataSourceImpl: TodoRemoteDataSource {
    private let client: TodoAPIClient

    public init(client: TodoAPIClient) {
        self.client = client
    }

    public convenience init(transport: any HTTPTransport) {
        self.init(client: TodoAPIClient(transport: transport))
    }

    public func fetchTodos() async throws(TodoError) -> [TodoDTO] {
        do {
            return try await client.fetchTodos()
        } catch {
            switch error {
            case .cancelled: throw .cancelled
            case .unauthorized: throw .unauthorized
            case .unreachable, .conflict, .badStatus, .malformedBody: throw .unavailable
            }
        }
    }
}
