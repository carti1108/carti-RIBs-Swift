import type { HTTPRequest, HTTPTransportShell } from "./generated/view-state";

/**
 * 채널 render 비용 측정(docs/building.md "채널 render 비용"). `?benchTodos=<N>`일 때만 켠다.
 * - 할 일 API(`GET /todos`)는 할 일 N개를 돌려준다.
 * - 채널 메시지마다 크기와 걸린 시간을 `window.__channelBench`에 쌓는다.
 *   - `swift`: 셸 → Swift 메시지 하나를 Swift가 처리한 시간(`syncMillis`). 그 안에서 Swift가 보낸 메시지의 셸 처리 시간은 뺀다.
 *     `reactMillis`는 Swift가 돌아온 뒤 React가 그 사이 바뀐 화면을 커밋하는 시간이다. React는 외부 스토어 갱신을
 *     microtask에서 커밋하므로, 그 뒤에 넣은 microtask까지의 시간으로 잰다(브라우저 그리기는 빠진다).
 *   - `shell`: Swift → 셸 메시지 하나를 스토어가 반영한 시간(`syncMillis`, `JSON.parse` 포함).
 * `performance.now`는 교차 출처 격리가 없으면 0.1ms 단위다.
 * 꺼져 있으면 아무것도 감싸지 않는다.
 */
export interface BenchRecord {
  side: "swift" | "shell";
  op: string;
  bytes: number;
  syncMillis: number;
  reactMillis?: number;
}

declare global {
  interface Window {
    __channelBench?: BenchRecord[];
  }
}

export const benchTodoCount: number | undefined = (() => {
  const value = Number(new URLSearchParams(location.search).get("benchTodos"));
  return Number.isInteger(value) && value > 0 ? value : undefined;
})();

const encoder = new TextEncoder();
const opOf = (message: string) => /"op":"(\w+)"/.exec(message)?.[1] ?? "?";

/** 셸 → Swift(`receive`)와 Swift → 셸(`send`)을 감싸 시간을 잰다. */
export function measureChannel(
  receive: (message: string) => void,
  send: (message: string) => void,
): { receive: (message: string) => void; send: (message: string) => void } {
  const records: BenchRecord[] = [];
  window.__channelBench = records;
  let nestedShellMillis = 0;
  return {
    receive(message) {
      const outerNested = nestedShellMillis;
      nestedShellMillis = 0;
      const start = performance.now();
      receive(message);
      const returned = performance.now();
      const record: BenchRecord = {
        side: "swift",
        op: opOf(message),
        bytes: encoder.encode(message).length,
        syncMillis: returned - start - nestedShellMillis,
      };
      records.push(record);
      queueMicrotask(() => {
        record.reactMillis = performance.now() - returned;
      });
      nestedShellMillis = outerNested;
    },
    send(message) {
      const start = performance.now();
      send(message);
      const syncMillis = performance.now() - start;
      nestedShellMillis += syncMillis;
      records.push({ side: "shell", op: opOf(message), bytes: encoder.encode(message).length, syncMillis });
    },
  };
}

/** `GET /todos`에 할 일 `count`개를 돌려주고, 나머지 요청은 `fallback`으로 보낸다. */
export function benchHTTPTransport(count: number, fallback: HTTPTransportShell): HTTPTransportShell {
  const todos = Array.from({ length: count }, (_, index) => ({
    id: index + 1,
    title: `할 일 ${index + 1} 우유 사기`,
    done: index % 3 === 0,
  }));
  const body = Array.from(encoder.encode(JSON.stringify(todos)));
  return {
    async send(request: HTTPRequest) {
      if (request.method !== "GET" || request.path !== "/todos") return fallback.send(request);
      return { kind: "success", value: { status: 200, body } };
    },
  };
}
