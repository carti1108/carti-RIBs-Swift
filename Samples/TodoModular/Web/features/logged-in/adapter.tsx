import { useEffect, useRef } from "react";
import type { LoggedInViewAction, LoggedInViewState } from "../../support/generated/view-state";
import { reactFeature } from "../../support/react-feature";
import { LoggedInView } from "./view";

/** Swift가 채우는 DOM 요소(`content`)를 React 트리의 한 자리에 붙인다. 순수 뷰에는 `children`으로 넘긴다. */
function ChildSlot({ content }: { content: Element }) {
  const slot = useRef<HTMLDivElement>(null);
  useEffect(() => {
    slot.current?.replaceChildren(content);
  }, [content]);
  return <div ref={slot} />;
}

/** 어댑터(ADR-0027). 앱 채널(ADR-0037)에서 받은 생성 타입을 순수 뷰에 넘긴다. Swift `LoggedInWebScreen.contentSlot`과 같은 이름을 쓴다. */
export const loggedInView = reactFeature<LoggedInViewState, LoggedInViewAction>((state, dispatch, slot) => {
  const content = slot("content");
  return (
    <LoggedInView
      userName={state.userName}
      // 경과 초라 number 범위를 넘지 않는다.
      sessionSeconds={Number(state.sessionSeconds)}
      onLogout={() => dispatch({ kind: "logoutTapped" })}
    >
      {content ? <ChildSlot content={content} /> : null}
    </LoggedInView>
  );
});
