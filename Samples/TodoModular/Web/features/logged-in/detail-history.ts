import { useEffect, useRef } from "react";

const tokenPrefix = "ribsDetail:";

/**
 * 열린 상세가 브라우저 기록 항목 하나를 차지하게 한다(ADR-0030). 셸이 맡는 화면별 동작이다(ADR-0048).
 * 브라우저가 그 항목을 벗어나면(뒤로 가기) `onLeft`로 공유 코드에 알린다. 상세를 떼는 일은 공유 코드가 한다.
 *
 * 기록은 이 화면보다 오래 남는다(새로고침, 로그아웃 뒤 재로그인, 앞으로 가기). 그래서 "지금 상세의 항목인가"는
 * `history.state`가 이 상세에 준 토큰과 같은지로만 판단한다. `history.back()`은 부르지 않는다. 비동기라 그 사이 열린 상세와 엇갈린다.
 */
export function useDetailHistory(detailScreenId: string | undefined, onLeft: () => void): void {
  const token = useRef<string | undefined>(undefined);
  const left = useRef(onLeft);
  left.current = onLeft;

  useEffect(() => {
    if (detailScreenId === undefined) {
      token.current = undefined;
      return;
    }
    const next = `${tokenPrefix}${detailScreenId}:${Date.now()}:${Math.random()}`;
    // 앱이 상세를 닫으면 그 항목이 기록에 남는다. 그 위에서 다시 열면 항목을 늘리지 않고 바꾼다.
    if (isDetailEntry(history.state)) {
      history.replaceState(next, "");
    } else {
      history.pushState(next, "");
    }
    token.current = next;
  }, [detailScreenId]);

  useEffect(() => {
    const onPopState = () => {
      if (token.current === undefined || history.state === token.current) return;
      token.current = undefined;
      left.current();
    };
    addEventListener("popstate", onPopState);
    return () => removeEventListener("popstate", onPopState);
  }, []);
}

function isDetailEntry(state: unknown): boolean {
  return typeof state === "string" && state.startsWith(tokenPrefix);
}
