import FeatureTodoListInterface
import RIBsChannel
import TodoCore

// 채널 render 비용 측정(docs/building.md "채널 render 비용"). 할 일 목록 상태를 render 메시지 문자열로 만드는 데
// 드는 시간과 메시지 크기를 잰다. 코덱은 bridge-gen 생성물이고(Generated/), 웹·Android 앱이 쓰는 것과 같은 출력이다.
// 실행: swift run -c release TodoChannelBench

let todoCounts = [3, 100, 1000]
let warmupRuns = 20
let minimumRuns = 50
let minimumDuration = Duration.milliseconds(500)

func makeState(todoCount: Int) -> TodoListViewState {
    let todos = (0..<todoCount).map { index in
        Todo(id: Int64(index + 1), title: "할 일 \(index + 1) 우유 사기", isDone: index.isMultiple(of: 3))
    }
    return TodoListViewState(todos: todos)
}

/// 상태 → `JSONValue` → envelope 문자열. 채널이 셸로 보내기 직전까지의 Swift 쪽 일이다.
func renderMessage(_ state: TodoListViewState) -> String {
    ChannelMessage.render(screenId: "1", state: TodoListChannelFeature.encodeState(state)).encoded()
}

func microseconds(_ duration: Duration) -> Double {
    let (seconds, attoseconds) = duration.components
    return Double(seconds) * 1_000_000 + Double(attoseconds) / 1_000_000_000_000
}

func percentile(_ sorted: [Duration], _ fraction: Double) -> Duration {
    sorted[min(sorted.count - 1, Int(Double(sorted.count) * fraction))]
}

func format(_ value: Double) -> String {
    let tenths = Int((value * 10).rounded())
    return "\(tenths / 10).\(tenths % 10)"
}

let clock = ContinuousClock()
print("| 할 일 수 | 메시지 크기(바이트) | 중앙값(µs) | p90(µs) | 반복 |")
print("|---|---|---|---|---|")
for todoCount in todoCounts {
    let state = makeState(todoCount: todoCount)
    let size = renderMessage(state).utf8.count
    for _ in 0..<warmupRuns { _ = renderMessage(state) }
    var samples: [Duration] = []
    let started = clock.now
    while samples.count < minimumRuns || clock.now - started < minimumDuration {
        let start = clock.now
        let message = renderMessage(state)
        samples.append(clock.now - start)
        precondition(message.utf8.count == size, "render output changed between runs")
    }
    let sorted = samples.sorted()
    print("| \(todoCount) | \(size) | \(format(microseconds(percentile(sorted, 0.5)))) | \(format(microseconds(percentile(sorted, 0.9)))) | \(samples.count) |")
}
