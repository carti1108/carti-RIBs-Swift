import type { HTTPRequest, HTTPTransportShell } from "./generated/view-state";

/** 응답을 이 시간 안에 다 받지 못하면 `unreachable`이다. 코어는 시간 제한을 두지 않는다(ADR-0043 결정 6). Android와 같다. */
const TIMEOUT_MILLIS = 10_000;

/**
 * 공유 코드의 `HTTPTransport`를 브라우저 `fetch`로 처리한다(ADR-0033, ADR-0043). `baseURL`은 요청 경로 앞에 붙는다(`/api` + `/todos`).
 * 상태 코드가 오류여도 응답을 돌려준다. 응답을 받지 못하거나 시간 제한을 넘기면 `unreachable`이다.
 * `baseURL`이 다른 출처면 브라우저가 CORS를 적용한다. 거부되면 `fetch`가 네트워크 오류와 같은 `TypeError`로 거절해
 * `unreachable`로 끝난다. 원인은 브라우저 콘솔에만 남는다.
 * Swift가 호출을 취소해도 요청은 끝까지 간다. 늦은 응답은 Swift 채널이 버린다.
 */
export function fetchHTTPTransport(baseURL: string): HTTPTransportShell {
  return {
    async send(request: HTTPRequest) {
      let response: Response;
      let bytes: ArrayBuffer;
      try {
        response = await fetch(baseURL + request.path, {
          method: request.method,
          headers: request.headers,
          body: request.body ?? undefined,
          signal: AbortSignal.timeout(TIMEOUT_MILLIS),
        });
        bytes = await response.arrayBuffer();
      } catch {
        return { kind: "failure", error: { kind: "unreachable" } };
      }
      return { kind: "success", value: { status: response.status, body: Array.from(new Uint8Array(bytes)) } };
    },
  };
}
